#!/bin/zsh
# Tests, builds and packs dist/Glow-<version>.dmg.
# For other people's Macs it also needs, in the environment:
#   GLOW_SIGN_ID         a "Developer ID Application: ..." identity (Apple Developer Program)
#   GLOW_NOTARY_PROFILE  a profile saved with: xcrun notarytool store-credentials
# Without them the disk image is made all the same, but macOS will block it on any other Mac.
set -e
cd "$(dirname "$0")"
./test.sh
./build.sh
version=$(<VERSION); dmg=dist/Glow-$version.dmg; stage=build/dmg
rm -rf $stage; mkdir -p $stage dist
ditto build/Glow.app $stage/Glow.app
ln -s /Applications $stage/Applications
hdiutil create -quiet -ov -volname Glow -srcfolder $stage -format UDZO $dmg
rm -rf $stage
if [[ -n $GLOW_SIGN_ID ]]; then
  codesign --force --timestamp --sign "$GLOW_SIGN_ID" $dmg
  if [[ -n $GLOW_NOTARY_PROFILE ]]; then
    xcrun notarytool submit $dmg --keychain-profile "$GLOW_NOTARY_PROFILE" --wait
    xcrun stapler staple $dmg
  else echo "Not notarized: GLOW_NOTARY_PROFILE is not set."; fi
else echo "Signed for this Mac only: GLOW_SIGN_ID is not set."; fi
shasum -a 256 $dmg
