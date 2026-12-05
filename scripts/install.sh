#!/usr/bin/env bash
# scripts/install.sh
#
# Builds WhisperFly and installs it into /Applications in one step.
#
# - The built app is *moved*, so only one copy with this bundle id exists.
#   Two copies confuse macOS: it may relaunch the one in the repository,
#   which has no permissions.
# - Permissions are reset only when they would not carry over: when the new
#   build's designated requirement differs from the installed one (always the
#   case for ad-hoc builds; never for rebuilds signed by setup-signing.sh).
#   The Accessibility pane is then opened so you can switch WhisperFly on.
#
# Usage:
#   ./scripts/install.sh              # same flags as build-app.sh
#   ./scripts/install.sh --universal

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILT_APP="$REPO_ROOT/WhisperFly.app"
INSTALLED_APP="/Applications/WhisperFly.app"
BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$REPO_ROOT/scripts/Info.plist")"
ACCESSIBILITY_PANE="x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"

# The requirement macOS checks permissions against, or empty if not installed.
designated_requirement() {
    [[ -d "$1" ]] || return 0
    codesign -d -r- "$1" 2>/dev/null | sed -n 's/^#* *designated => //p'
}

"$REPO_ROOT/scripts/build-app.sh" "$@"

OLD_REQUIREMENT="$(designated_requirement "$INSTALLED_APP")"
NEW_REQUIREMENT="$(designated_requirement "$BUILT_APP")"

echo "==> Quitting WhisperFly..."
osascript -e "tell application id \"$BUNDLE_ID\" to quit" 2>/dev/null || true
pkill -x WhisperFly 2>/dev/null || true
sleep 1

echo "==> Installing to $INSTALLED_APP..."
rm -rf "$INSTALLED_APP"
mv "$BUILT_APP" "$INSTALLED_APP"

if [[ "$OLD_REQUIREMENT" != "$NEW_REQUIREMENT" ]]; then
    echo "==> Signature changed — old permission rows would not match. Resetting them."
    "$REPO_ROOT/scripts/reset-permissions.sh" --no-open
    open "$INSTALLED_APP"
    open "$ACCESSIBILITY_PANE"
    echo ""
    echo "Switch WhisperFly ON in the window that opened, then restart WhisperFly."
else
    open "$INSTALLED_APP"
    echo "==> Done. Permissions kept."
fi
