#!/bin/bash
set -e
cd "$(dirname "$0")"

echo "Сборка..."
swift build 2>&1 | grep -v "^Build complete"

APP="$PWD/Kafkana.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
mkdir -p "$APP/Contents/Resources"

cp .build/debug/Kafkana "$APP/Contents/MacOS/Kafkana"

# Копируем иконку
if [ -f "Sources/Kafkana/Resources/AppIcon.icns" ]; then
    cp "Sources/Kafkana/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi

# Копируем ресурсы SPM bundle если есть
if [ -d ".build/debug/Kafkana_Kafkana.bundle" ]; then
    cp -r ".build/debug/Kafkana_Kafkana.bundle" "$APP/Contents/Resources/"
fi

cat > "$APP/Contents/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>Kafkana</string>
    <key>CFBundleDisplayName</key>
    <string>Kafkana</string>
    <key>CFBundleIdentifier</key>
    <string>com.mezentsev.kafkana</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleExecutable</key>
    <string>Kafkana</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>CFBundleSupportedPlatforms</key>
    <array>
        <string>MacOSX</string>
    </array>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>NSSupportsAutomaticTermination</key>
    <false/>
    <key>NSSupportsSuddenTermination</key>
    <false/>
</dict>
</plist>
EOF

echo "Запуск..."
open "$APP"
