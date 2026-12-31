#!/bin/zsh
# Checks everything that can be checked without touching the screen.
set -e
cd "$(dirname "$0")"
./build.sh tools
build/tools/Glow.app/Contents/MacOS/Glow --test
