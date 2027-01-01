#!/bin/zsh
# Builds build/Glow.app for Apple silicon and Intel.
#   ./build.sh          the app
#   ./build.sh tools    with the checking tools in it (see test.sh), for this Mac only, into build/tools
# Signing: ad hoc, which is enough for this Mac. To give the app to others, set GLOW_SIGN_ID to a
# "Developer ID Application" identity and run release.sh.
set -e
cd "$(dirname "$0")"
out=build; archs=(arm64 x86_64); flags=()
if [[ $1 == tools ]]; then out=build/tools; archs=($(uname -m)); flags=(-D TOOLS); fi
app=$out/Glow.app
rm -rf $app && mkdir -p $app/Contents/{MacOS,Resources} build/obj

pids=()
for a in $archs; do
  swiftc -Osize -swift-version 5 -module-name Glow $flags -target $a-apple-macosx14.0 -o build/obj/$a${1:+-$1} src/*.swift & pids+=($!)
done
for p in $pids; do wait $p; done
parts=(); for a in $archs; do parts+=(build/obj/$a${1:+-$1}); done
lipo -create -output $app/Contents/MacOS/Glow $parts
[[ $1 == tools ]] || strip -x $app/Contents/MacOS/Glow          # names only a debugger reads; build/obj keeps them

cp LICENSE docs/making-effects.md assets/Glow.icns $app/Contents/Resources/
cp -R effects $app/Contents/Resources/Effects
mkdir -p $app/Contents/Resources/{en,el}.lproj          # tells macOS which languages there are
tools/actions.sh $app $archs
# A copy for checking has them out of macOS's sight, or its actions would turn up in Shortcuts next to the real ones.
if [[ $1 == tools && -d $app/Contents/Resources/Metadata.appintents ]]; then mkdir $app/Contents/Resources/Checked; mv $app/Contents/Resources/Metadata.appintents $app/Contents/Resources/Checked/; fi
version=$(<VERSION)
cat > $app/Contents/Info.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Glow</string>
<key>CFBundleIdentifier</key><string>${GLOW_BUNDLE_ID:-local.glow${1:+.$1}}</string>
<key>CFBundleName</key><string>Glow</string>
<key>CFBundleDisplayName</key><string>Glow</string>
<key>CFBundleIconFile</key><string>Glow</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>$version</string>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleLocalizations</key><array><string>en</string><string>el</string></array>
<key>UTExportedTypeDeclarations</key><array><dict>
<key>UTTypeIdentifier</key><string>io.github.anpapag1.gloweffect</string>
<key>UTTypeDescription</key><string>Glow effect</string>
<key>UTTypeConformsTo</key><array><string>com.apple.package</string></array>
<key>UTTypeTagSpecification</key><dict><key>public.filename-extension</key><array><string>gloweffect</string></array></dict>
</dict><dict>
<key>UTTypeIdentifier</key><string>io.github.anpapag1.glowsettings</string>
<key>UTTypeDescription</key><string>Glow settings</string>
<key>UTTypeConformsTo</key><array><string>public.json</string></array>
<key>UTTypeTagSpecification</key><dict><key>public.filename-extension</key><array><string>glowsettings</string></array></dict>
</dict></array>
<key>CFBundleDocumentTypes</key><array><dict>
<key>CFBundleTypeName</key><string>Glow effect</string>
<key>CFBundleTypeRole</key><string>Viewer</string>
<key>LSHandlerRank</key><string>Owner</string>
<key>LSItemContentTypes</key><array><string>io.github.anpapag1.gloweffect</string></array>
</dict><dict>
<key>CFBundleTypeName</key><string>Glow settings</string>
<key>CFBundleTypeRole</key><string>Viewer</string>
<key>LSHandlerRank</key><string>Owner</string>
<key>LSItemContentTypes</key><array><string>io.github.anpapag1.glowsettings</string></array>
</dict></array>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
<key>NSHumanReadableCopyright</key><string>Based on Veylit, MIT License</string>
</dict></plist>
PLIST
plutil -lint -s $app/Contents/Info.plist
if [[ -n $GLOW_SIGN_ID ]]; then codesign --force --options runtime --timestamp --sign "$GLOW_SIGN_ID" $app
else codesign --force --options runtime --sign - $app; fi
codesign --verify --strict $app
