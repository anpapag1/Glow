#!/bin/zsh
set -e
cd "$(dirname "$0")"
rm -rf build && mkdir -p build/Glow.app/Contents/{MacOS,Resources}
swiftc -O -swift-version 5 -module-name Glow -target arm64-apple-macosx14.0 -o build/Glow.app/Contents/MacOS/Glow src/*.swift
cp LICENSE assets/Glow.icns build/Glow.app/Contents/Resources/
cat > build/Glow.app/Contents/Info.plist <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Glow</string>
<key>CFBundleIdentifier</key><string>local.glow</string>
<key>CFBundleName</key><string>Glow</string>
<key>CFBundleIconFile</key><string>Glow</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force --sign - build/Glow.app
