#!/bin/zsh
# Checks everything that can be checked without touching the screen, in parts side by side.
set -e
cd "$(dirname "$0")"
./build.sh tools
export GLOW_EFFECTS=$PWD/effects
pids=()
rm -rf build/try && mkdir -p build/try
( GLOW_EFFECTS=$PWD/build/try/Effects build/tools/Glow.app/Contents/MacOS/Glow --test adding
  GLOW_EFFECTS=$PWD/build/try/MCP python3 tools/mcp_test.py build/tools/Glow.app/Contents/MacOS/Glow
  build/tools/Glow.app/Contents/MacOS/Glow --test rules ) & pids+=($!)      # after the AI's tools: both save rules and tabs, in the same place
for part in notch plain; do build/tools/Glow.app/Contents/MacOS/Glow --test $part & pids+=($!); done
bad=0; for p in $pids; do wait $p || bad=1; done
exit $bad
