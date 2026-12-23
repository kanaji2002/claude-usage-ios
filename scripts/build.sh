#!/bin/bash
# dist/ClaudeUsage.app を作る。--install を付けると ~/Applications に入れて起動する。
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
APP=dist/ClaudeUsage.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/ClaudeUsage" "$APP/Contents/MacOS/"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>com.kanaji2002.claude-usage</string>
    <key>CFBundleName</key><string>ClaudeUsage</string>
    <key>CFBundleExecutable</key><string>ClaudeUsage</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>CFBundleDevelopmentRegion</key><string>ja</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
codesign --force --sign - "$APP"
echo "作成しました: $APP"

if [[ "${1:-}" == "--install" ]]; then
    mkdir -p "$HOME/Applications"
    pkill -x ClaudeUsage 2>/dev/null && sleep 1 || true
    rm -rf "$HOME/Applications/ClaudeUsage.app"
    cp -R "$APP" "$HOME/Applications/"
    open "$HOME/Applications/ClaudeUsage.app"
    echo "起動しました: ~/Applications/ClaudeUsage.app"
fi
