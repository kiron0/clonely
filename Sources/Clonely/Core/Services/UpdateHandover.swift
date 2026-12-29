import Foundation

struct UpdateHandover {
    let staged: URL
    let destination: URL
    let current: URL
    let requirement: String

    static func destination(for current: URL, shared: URL = URL(fileURLWithPath: "/Applications/Clonely.app")) -> URL {
        let isReadOnly = (try? current.resourceValues(forKeys: [.volumeIsReadOnlyKey]))?.volumeIsReadOnly ?? false
        return current.path.contains("/AppTranslocation/") || isReadOnly ? shared : current
    }

    private var needsAdministrator: Bool {
        let files = FileManager.default
        if !files.isWritableFile(atPath: destination.deletingLastPathComponent().path) { return true }
        return files.fileExists(atPath: destination.path) && !files.isWritableFile(atPath: destination.path)
    }

    func start(afterExitOf process: Int32) throws {
        let relaunch = Process()
        relaunch.executableURL = URL(fileURLWithPath: "/bin/bash")
        relaunch.arguments = [
            "-c", "nohup \"$@\" >/dev/null 2>&1 &", "clonely-update",
            "/bin/bash", "-c", Self.relaunchScript, "clonely-relaunch", String(process), staged.path, destination.path, current.path,
            needsAdministrator ? administratorScript : "", requirement,
        ]
        relaunch.standardInput = FileHandle.nullDevice
        relaunch.standardOutput = FileHandle.nullDevice
        relaunch.standardError = FileHandle.nullDevice
        try relaunch.run()
        relaunch.waitUntilExit()
        guard relaunch.terminationStatus == 0 else { throw UpdateProblem.installerFailed }
    }

    var administratorScript: String {
        let command = ["/usr/bin/env", "-i", "PATH=/usr/bin:/bin:/usr/sbin:/sbin", "/bin/bash", "-c",
                       Self.swapFunction + "\nswap_app \"$1\" \"$2\" \"$3\"\n", "clonely-swap", staged.path, destination.path, requirement]
            .map { "'" + $0.replacingOccurrences(of: "'", with: "'\\''") + "'" }
            .joined(separator: " ")
        let literal = command.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        return "do shell script \"\(literal)\" with prompt \"Clonely needs your password to install the update.\" with administrator privileges"
    }

    private static let swapFunction = """
        swap_app() {
            local SOURCE="$1" TARGET="$2" REQUIREMENT="$3" FOLDER WORK
            FOLDER="$(dirname "$TARGET")"
            WORK="$FOLDER"
            mkdir -p "$FOLDER" || return 1
            if [ "$(/usr/bin/id -u)" -eq 0 ]; then
                WORK="$(/usr/bin/mktemp -d /private/var/root/clonely.XXXXXX)" || return 1
            fi
            local NEW="$WORK/.Clonely.new.$$" OLD="$WORK/.Clonely.old.$$"
            rm -rf "$NEW" "$OLD"
            ditto "$SOURCE" "$NEW" || { rm -rf "$NEW"; return 1; }
            if [ "$(/usr/bin/id -u)" -eq 0 ]; then
                /usr/sbin/chown -R root:wheel "$NEW" || { rm -rf "$NEW"; return 1; }
            fi
            /usr/bin/codesign --verify --deep --strict -R "=$REQUIREMENT" "$NEW" >/dev/null 2>&1 || { rm -rf "$NEW"; return 1; }
            if [ -e "$TARGET" ]; then
                mv "$TARGET" "$OLD" || { rm -rf "$NEW"; return 1; }
            fi
            if [ ! -e "$TARGET" ] && [ ! -L "$TARGET" ] && mv "$NEW" "$TARGET"; then
                rm -rf "$OLD"
                [ "$WORK" = "$FOLDER" ] || rmdir "$WORK" 2>/dev/null
            else
                rm -rf "$NEW"
                if [ -e "$OLD" ]; then mv "$OLD" "$TARGET"; fi
                return 1
            fi
            xattr -rd com.apple.quarantine "$TARGET" 2>/dev/null || true
            return 0
        }
        """

    private static let relaunchScript = """
        set -uo pipefail
        \(swapFunction)
        PROCESS="$1" SOURCE="$2" TARGET="$3" CURRENT="$4" ADMINISTRATOR="$5" REQUIREMENT="$6"
        while /bin/kill -0 "$PROCESS" 2>/dev/null; do sleep 0.1; done
        if [ -n "$ADMINISTRATOR" ]; then
            /usr/bin/osascript -e "$ADMINISTRATOR" >/dev/null 2>&1
        else
            swap_app "$SOURCE" "$TARGET" "$REQUIREMENT"
        fi
        STATUS=$?
        rm -rf "$(dirname "$(dirname "$SOURCE")")"
        if [ "$STATUS" -eq 0 ] && [ -d "$TARGET" ]; then open "$TARGET"; else open "$CURRENT"; fi
        """
}
