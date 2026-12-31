#!/bin/zsh
# Tests, builds and packs dist/Glow-<version>.dmg.
# For other people's Macs it also needs, in the environment:
#   GLOW_SIGN_ID         a "Developer ID Application: ..." identity (Apple Developer Program)
#   GLOW_NOTARY_PROFILE  a profile saved with: xcrun notarytool store-credentials
# Without them the disk image is made all the same, but macOS asks people to allow the app by hand.
# The first run fetches dmgbuild, which lays out the disk image's window, into build/venv.
set -e
cd "$(dirname "$0")"
./test.sh & tests=$!
./build.sh
wait $tests
if ! build/venv/bin/python -c "import dmgbuild" 2>/dev/null; then
  python3 -m venv --clear build/venv
  build/venv/bin/python -m pip -q --disable-pip-version-check install dmgbuild==2.0.0
fi
version=$(<VERSION); dmg=dist/Glow-$version.dmg
mkdir -p dist; rm -f $dmg
build/venv/bin/python -m dmgbuild -s tools/dmg.py -D app=build/Glow.app "Glow $version" $dmg > build/dmg.log || { cat build/dmg.log; exit 1; }
hdiutil verify -quiet $dmg
# The app has to come out of the image as whole as it went in.
mount=$(mktemp -d); hdiutil attach -quiet -nobrowse -readonly -mountpoint $mount $dmg
codesign --verify --deep --strict $mount/Glow.app && sound=1 || sound=
hdiutil detach -quiet $mount; rmdir $mount
[[ -n $sound ]] || { echo "The app in the disk image has a broken signature."; exit 1; }
if [[ -n $GLOW_SIGN_ID ]]; then
  codesign --force --timestamp --sign "$GLOW_SIGN_ID" $dmg
  if [[ -n $GLOW_NOTARY_PROFILE ]]; then
    xcrun notarytool submit $dmg --keychain-profile "$GLOW_NOTARY_PROFILE" --wait
    xcrun stapler staple $dmg
  else echo "Not notarized: GLOW_NOTARY_PROFILE is not set."; fi
else echo "Not signed with a Developer ID: GLOW_SIGN_ID is not set."; fi
(cd dist && shasum -a 256 Glow-$version.dmg | tee Glow-$version.dmg.sha256)
