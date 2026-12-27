#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
PHASE="${1:-regression}"
[[ $# -eq 0 ]] || shift
ARGS=(test)

case "$PHASE" in
    regression) ;;
    integration) ARGS+=(--filter 'LauncherIntegrationTests|CloneInstallationTests') ;;
    *) echo "Unknown test phase: $PHASE. Use regression or integration." >&2; exit 2 ;;
esac

cd "$ROOT_DIR"
swift "${ARGS[@]}" "$@" 2>&1
