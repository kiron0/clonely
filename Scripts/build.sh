#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

APP_NAME="Clonely"
LAUNCHER="clonely-launcher"
BUNDLE_ID="io.coreify.clonely"
VERSION=$(awk -F'"' '/"version"/ { print $4; exit }' "$ROOT_DIR/package.json")
APP_DIR="$ROOT_DIR/.build/$APP_NAME.app"
CONTENTS="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS/MacOS"
RESOURCES_DIR="$CONTENTS/Resources"
MIN_MACOS=$(/usr/libexec/PlistBuddy -c "Print :LSMinimumSystemVersion" "$ROOT_DIR/Support/Info.plist")
SDK_VERSION=$(xcrun --sdk macosx --show-sdk-version)

cd "$ROOT_DIR"

echo "▶ Building $APP_NAME (release)..."
build_for() {
    local arch="$1"
    local args=(-c release --triple "$arch-apple-macosx$MIN_MACOS" --scratch-path "$ROOT_DIR/.build/$arch"
        -Xlinker -platform_version -Xlinker macos -Xlinker "$MIN_MACOS" -Xlinker "$SDK_VERSION")
    if [[ -n "${CLONELY_BUILD_SYSTEM:-}" ]]; then args+=(--build-system "$CLONELY_BUILD_SYSTEM"); fi
    swift build "${args[@]}" > "$ROOT_DIR/.build/$arch.log" 2>&1 || { cat "$ROOT_DIR/.build/$arch.log" >&2; return 1; }
    grep "warning:" "$ROOT_DIR/.build/$arch.log" | grep -v "architecture is deprecated\|build-system native" || true
    swift build "${args[@]}" --show-bin-path 2>/dev/null > "$ROOT_DIR/.build/$arch.path"
}
mkdir -p "$ROOT_DIR/.build"
ARCHITECTURES=(arm64 x86_64)
BUILDS=()
for ARCH in "${ARCHITECTURES[@]}"; do build_for "$ARCH" & BUILDS+=($!); done
for BUILD in "${BUILDS[@]}"; do wait "$BUILD"; done

join() {
    local name="$1" destination="$2" parts=() arch
    for arch in "${ARCHITECTURES[@]}"; do parts+=("$(cat "$ROOT_DIR/.build/$arch.path")/$name"); done
    lipo -create "${parts[@]}" -output "$destination"
}

echo "▶ Packaging $APP_NAME.app..."
rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
join "$APP_NAME" "$MACOS_DIR/$APP_NAME"
join "$LAUNCHER" "$RESOURCES_DIR/$LAUNCHER"
chmod +x "$MACOS_DIR/$APP_NAME" "$RESOURCES_DIR/$LAUNCHER"
cp "$ROOT_DIR/Support/Info.plist" "$CONTENTS/Info.plist"
cp "$ROOT_DIR/CHANGELOG.md" "$RESOURCES_DIR/"
cp -R "$ROOT_DIR/Support/Fonts" "$RESOURCES_DIR/Fonts"
PARTIAL_PLIST="$(mktemp)"
trap 'rm -f "$PARTIAL_PLIST"' EXIT
xcrun actool "$ROOT_DIR/Support/Assets.xcassets" "$ROOT_DIR/Support/Icons/AppIcon.icon" --compile "$RESOURCES_DIR" \
    --platform macosx --minimum-deployment-target "$MIN_MACOS" --accent-color AccentColor --app-icon AppIcon \
    --output-partial-info-plist "$PARTIAL_PLIST" --errors --output-format human-readable-text >/dev/null
cp "$ROOT_DIR/Support/Icons/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"
if ! xcrun assetutil --info "$RESOURCES_DIR/Assets.car" | grep '"Name" : "AppIcon"' >/dev/null; then
    echo "❌ The adaptive icon is missing from Assets.car. Build with Xcode 26 or later." >&2
    exit 1
fi
printf 'APPL????' > "$CONTENTS/PkgInfo"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$CONTENTS/Info.plist"

IDENTITY="${CLONELY_CODESIGN_IDENTITY:--}"
sign() {
    local target="$1" identifier="$2"
    if [[ "$IDENTITY" == "-" ]]; then
        codesign --force --options runtime --identifier "$identifier" --sign - \
            --requirements "=designated => identifier \"$identifier\"" "$target"
    else
        codesign --force --options runtime --identifier "$identifier" --sign "$IDENTITY" "$target"
    fi
}
sign "$RESOURCES_DIR/$LAUNCHER" "$BUNDLE_ID.launcher"
sign "$APP_DIR" "$BUNDLE_ID"

REQUIREMENT=$(codesign --display --requirements - "$APP_DIR" 2>&1 || true)
if ! grep -q "designated => .*identifier \"$BUNDLE_ID\"" <<<"$REQUIREMENT" || grep -q 'cdhash' <<<"$REQUIREMENT"; then
    echo "❌ Unstable designated requirement. macOS privacy grants would reset on every update:" >&2
    echo "$REQUIREMENT" >&2
    exit 1
fi
codesign --verify --strict --deep "$APP_DIR"
for BINARY in "$MACOS_DIR/$APP_NAME" "$RESOURCES_DIR/$LAUNCHER"; do
    ARCHS=" $(lipo -archs "$BINARY") "
    if [[ "$ARCHS" != *" arm64 "* || "$ARCHS" != *" x86_64 "* ]]; then
        echo "❌ $BINARY doesn't run on both Apple silicon and Intel Macs." >&2
        exit 1
    fi
done
for BINARY in "$APP_DIR" "$RESOURCES_DIR/$LAUNCHER"; do
    if ! codesign --display --verbose=2 "$BINARY" 2>&1 | grep "flags=.*runtime" >/dev/null; then
        echo "❌ $BINARY was signed without the hardened runtime." >&2
        exit 1
    fi
done
echo "✅ $APP_NAME.app ready: $APP_DIR"

if [[ "${1:-}" == "--run" ]]; then
    echo "▶ Launching $APP_NAME..."
    open "$APP_DIR"
fi
