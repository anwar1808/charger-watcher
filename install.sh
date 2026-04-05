#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
BINARY="$SCRIPT_DIR/.build/release/ChargerWatcher"
APP_DIR="$HOME/Applications/ChargerWatcher.app"
PLIST="$HOME/Library/LaunchAgents/com.annie.chargerwatcher.plist"

echo "Building..."
cd "$SCRIPT_DIR"
swift build -c release

echo "Creating app bundle at $APP_DIR..."
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS"

cp "$BINARY" "$APP_DIR/Contents/MacOS/ChargerWatcher"

cat > "$APP_DIR/Contents/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>ChargerWatcher</string>
    <key>CFBundleIdentifier</key>
    <string>com.annie.chargerwatcher</string>
    <key>CFBundleName</key>
    <string>ChargerWatcher</string>
    <key>CFBundleVersion</key>
    <string>1.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
</dict>
</plist>
EOF

echo "Installing LaunchAgent for auto-start on login..."
cat > "$PLIST" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.annie.chargerwatcher</string>
    <key>ProgramArguments</key>
    <array>
        <string>$APP_DIR/Contents/MacOS/ChargerWatcher</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
</dict>
</plist>
EOF

# Stop any running instance first
launchctl unload "$PLIST" 2>/dev/null || true
pkill -f ChargerWatcher 2>/dev/null || true
sleep 1

echo "Starting ChargerWatcher..."
launchctl load "$PLIST"

echo ""
echo "Done. ChargerWatcher is running in your menu bar."
echo "It will auto-start on every login."
echo ""
echo "To uninstall: launchctl unload $PLIST && rm -rf '$APP_DIR' '$PLIST'"
