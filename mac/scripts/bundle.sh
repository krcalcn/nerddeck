#!/bin/bash
# Builds NerdDeck.app and installs it in ~/Applications.
set -euo pipefail

cd "$(dirname "$0")/.."
built=build/NerdDeck.app
installed="$HOME/Applications/NerdDeck.app"

if [ -e "$installed" ]; then
    id=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$installed/Contents/Info.plist" 2>/dev/null || true)
    if [ "$id" != io.github.krcalcn.nerddeck ]; then
        echo "$installed is a different app, so it was left alone." >&2
        exit 1
    fi
    if pgrep -f "$installed/Contents/MacOS/NerdDeck" >/dev/null; then
        echo "Quit NerdDeck from its menu first, then run this again." >&2
        exit 1
    fi
fi

swift build -c release --product NerdDeck
rm -rf "$built"
mkdir -p "$built/Contents/MacOS" "$built/Contents/Resources"
cp Info.plist "$built/Contents/Info.plist"
cp "$(swift build -c release --show-bin-path)/NerdDeck" "$built/Contents/MacOS/NerdDeck"
cp hooks/nerddeck-claude-hook "$built/Contents/Resources/nerddeck-claude-hook"
codesign --force --sign - "$built"

mkdir -p "$HOME/Applications"
rm -rf "$installed"
cp -R "$built" "$installed"
echo "Installed $installed"
