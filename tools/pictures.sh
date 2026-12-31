#!/bin/zsh
# Makes the README's pictures again, from the effects themselves. Fetches Pillow into build/venv the first time.
set -e
cd "$(dirname "$0")/.."
./build.sh tools
glow=build/tools/Glow.app/Contents/MacOS/Glow
same=(-intensity 1 -speed 1 -wakeStyle rotate -livingLight YES -looks '"{}"' -AppleLanguages '(en)')       # not the settings of whoever runs this
build/venv/bin/python -c "import PIL" 2>/dev/null || { python3 -m venv build/venv; build/venv/bin/python -m pip -q --disable-pip-version-check install pillow; }
mkdir -p docs/images
$glow --banner docs/images/banner.png $same & pids=($!)
export GLOW_EFFECTS=$PWD/build/no-effects
for page in wake connections battery general; do $glow --snapshot docs/images/settings-$page.png -page $page $same > /dev/null & pids+=($!); done
yours='"{\"light.storage\":{\"effect\":\"plugin:glow.fireflies\",\"colours\":[{\"r\":0.1,\"g\":0.8,\"b\":0.85},{\"r\":0.15,\"g\":0.35,\"b\":1}]}}"'
GLOW_EFFECTS=$PWD/effects $glow --snapshot docs/images/settings-effects.png $same -page effects > /dev/null & pids+=($!)
GLOW_EFFECTS=$PWD/effects $glow --snapshot docs/images/settings-customise.png $same -page connections -customize light.storage -looks $yours > /dev/null & pids+=($!)
rules='"[{\"id\":\"a\",\"name\":\"Take a break\",\"on\":true,\"when\":{\"kind\":\"every\",\"value\":\"50\"}},{\"id\":\"b\",\"name\":\"The build is done\",\"on\":true,\"when\":{\"kind\":\"signal\",\"value\":\"build-done\"}},{\"id\":\"c\",\"name\":\"\",\"on\":true,\"when\":{\"kind\":\"camera\"}},{\"id\":\"d\",\"name\":\"My photo drive\",\"on\":true,\"when\":{\"kind\":\"device\",\"value\":\"0781:5581\",\"label\":\"SanDisk Ultra\"}}]"'
looks='"{\"rule:a\":{\"effect\":\"plugin:glow.tide\"},\"rule:b\":{\"effect\":\"light.network\"},\"rule:c\":{\"effect\":\"light.audio\",\"colours\":[{\"r\":0.2,\"g\":0.9,\"b\":0.4}]},\"rule:d\":{\"effect\":\"plugin:glow.fireflies\"}}"'
GLOW_EFFECTS=$PWD/effects $glow --snapshot docs/images/settings-rules.png $same -page rules -rules $rules -looks $looks > /dev/null & pids+=($!)
for group in wake connections battery; do
  ( dir=build/film/$group; rm -rf $dir; mkdir -p $dir
    $glow --film $dir --group $group $same
    build/venv/bin/python - $dir docs/images/$group.webp <<'PY'
import glob, sys
from PIL import Image
frames = [Image.open(f).convert("RGB") for f in sorted(glob.glob(sys.argv[1] + "/*.png"))]
frames[0].save(sys.argv[2], save_all=True, append_images=frames[1:], duration=33, loop=0, quality=80, method=4)
PY
  ) & pids+=($!)
done
for p in $pids; do wait $p; done
sips -Z 1000 docs/images/settings-*.png > /dev/null
rm -rf build/film
