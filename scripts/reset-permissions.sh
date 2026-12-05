#!/usr/bin/env bash
# scripts/reset-permissions.sh
#
# Removes every macOS privacy permission (TCC) WhisperFly has: Accessibility,
# Microphone, Screen Recording and any other. Use it after an ad-hoc rebuild,
# when old permission rows point at a previous build and text is only copied
# instead of pasted.
#
# Usage:
#   ./scripts/reset-permissions.sh          # quit, reset, reopen /Applications/WhisperFly.app
#   ./scripts/reset-permissions.sh --no-open
#
# No password is needed: `tccutil reset` only touches the current user's rows.
# After the reset macOS asks for each permission again on first use.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# Same bundle identifier the build stamps into the app.
BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$REPO_ROOT/scripts/Info.plist")"
APP="/Applications/WhisperFly.app"

echo "==> Quitting WhisperFly..."
osascript -e "tell application id \"$BUNDLE_ID\" to quit" 2>/dev/null || true
pkill -x WhisperFly 2>/dev/null || true

echo "==> Resetting all permissions for $BUNDLE_ID..."
tccutil reset All "$BUNDLE_ID"

if [[ "${1:-}" != "--no-open" && -d "$APP" ]]; then
    echo "==> Opening $APP — grant the permissions it asks for."
    open "$APP"
fi
