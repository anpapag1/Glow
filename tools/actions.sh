#!/bin/zsh
# Puts Metadata.appintents into an app, which is where Shortcuts finds Glow's actions. Run by build.sh, before signing.
#   tools/actions.sh <app> <architecture>...
# Xcode does this by itself for a project. Here the compiler writes down what src/Actions.swift says, and Xcode's own program turns
# that into what macOS reads. The command line tools don't have that program; without it Glow is whole except for the actions.
set -e
cd "$(dirname "$0")/.."
app=$1; shift
if ! extract=$(xcrun --find appintentsmetadataprocessor 2>/dev/null); then
  echo "No Xcode here: Glow is built without its actions for Shortcuts."; exit 0
fi
work=$(mktemp -d build/actions.XXXXXX); trap 'rm -rf $work' EXIT
sdk=$(xcrun --sdk macosx --show-sdk-path)
echo '["AppIntent", "AppEntity", "AppEnum", "EntityQuery"]' > $work/protocols.json
swiftc -frontend -typecheck -swift-version 5 -module-name Glow -target $1-apple-macosx14.0 -sdk $sdk \
  -const-gather-protocols-file $work/protocols.json -emit-const-values-path $work/Actions.swiftconstvalues \
  -primary-file src/Actions.swift ${(@)$(print -l src/*.swift):#src/Actions.swift}
print -l $PWD/src/Actions.swift > $work/sources; print -l $PWD/$work/Actions.swiftconstvalues > $work/values
targets=(); for a in $@; do targets+=(--target-triple $a-apple-macosx14.0); done
# It ends well even when it has found nothing to write, so look for the file too.
$extract --output $app/Contents/Resources --toolchain-dir ${extract%/usr/bin/*} --module-name Glow --sdk-root $sdk \
  --xcode-version $(xcodebuild -version | awk '/Build version/ {print $3}') --platform-family macOS --deployment-target 14.0 $targets \
  --binary-file $app/Contents/MacOS/Glow --source-file-list $work/sources --swift-const-vals-list $work/values \
  --compile-time-extraction --deployment-aware-processing --no-app-shortcuts-localization --force > $work/log 2>&1 \
  && [[ -s $app/Contents/Resources/Metadata.appintents/extract.actionsdata ]] || { cat $work/log; echo "The actions for Shortcuts couldn't be made."; exit 1; }
cp assets/el.strings $app/Contents/Resources/el.lproj/Localizable.strings
