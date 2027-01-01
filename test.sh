#!/bin/zsh
# Checks everything that can be checked without touching the screen, in parts side by side.
set -e
cd "$(dirname "$0")"
./build.sh tools
export GLOW_EFFECTS=$PWD/effects
pids=()
rm -rf build/try && mkdir -p build/try
( GLOW_EFFECTS=$PWD/build/try/Effects build/tools/Glow.app/Contents/MacOS/Glow --test adding
  GLOW_EFFECTS=$PWD/build/try/MCP python3 tools/mcp_test.py build/tools/Glow.app/Contents/MacOS/Glow ) & pids+=($!)
for part in rules notch plain; do build/tools/Glow.app/Contents/MacOS/Glow --test $part & pids+=($!); done
bad=0; for p in $pids; do wait $p || bad=1; done
# After the others, because it changes the strength and speed that they draw with.
GLOW_EFFECTS=$PWD/build/try/File/Effects build/tools/Glow.app/Contents/MacOS/Glow --test file || bad=1
exit $bad
