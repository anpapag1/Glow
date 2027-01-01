# Your settings in a file

**Settings › General › Save to a file…** puts everything you've set up in one file, `My Glow.glowsettings`. On another Mac, or after a
clean install, open it with **Open from a file…** or double-click it. Glow never goes online, so moving the file is up to you: AirDrop,
a USB stick, or whatever you use already.

## What's in it

- The settings: strength, speed, the palette, which effects are on, how the Mac wakes up, which screen plays, when Glow stays quiet, and the
  battery's levels.
- How you've customised each effect: its colours, strength, speed, sliders, and which effect plays.
- Your rules.
- The effects you've added, both files of each, so that nothing you chose is missing on the other Mac.

What is about one Mac stays there: whether Glow is paused, a timer that runs, opening at login, and how well its graphics card did with each effect.

**If you share it:** rules carry the names and ids of your devices and apps, and the names you gave them. The file is plain JSON, so
you can read it in any text editor first, and take out what you'd rather keep.

## Opening one

Glow shows what's in the file and asks. If you choose **Replace**:

1. It looks over each effect it doesn't have yet, as it does when you add one. If it turns any away, it tells you why and asks again.
2. It keeps a copy of what you have now.
3. Your settings, customised effects and rules give way to the ones in the file. What the file doesn't mention goes back to how Glow
   came. Effects you've added stay. If the file has another version of one, yours goes to the Bin.

It's all or nothing: if something goes wrong on the way, everything is put back.

**Undo** stays on the General page until you close it, even if you quit Glow. It brings back what you had before you opened the file,
so anything you've changed since is lost.

## A file from someone else

It can't do more than you could by hand in Settings. Values out of range are brought back in, a damaged file is refused whole, and
effects are checked like any other. Rules only play effects; they never run anything. A file may have up to 50 rules and 100 effects,
and be up to 16 MB.

A file from a newer Glow opens too. What your version doesn't know is left out, and Glow says so.

## The format

```json
{
  "format": 1,
  "glow": "0.1.0",
  "settings": { "intensity": 1.2, "outLight": false, "wakeStyle": "silk" },
  "looks": { "pairLight": { "colours": [], "controls": {}, "effect": "plugin:glow.tide", "speed": 1, "strength": 1.2 } },
  "rules": [{ "id": "r1a2b3c4d", "name": "Call", "on": true, "when": { "ends": false, "kind": "camera", "value": "" } }],
  "effects": [{ "effect.json": "…", "effect.metal": "…" }]
}
```

Only `format` has to be there. The two files of an effect are kept as text, exactly as they were.

When you add a setting to Glow's source, add its key to `SettingsFile.carried` in `src/SettingsFile.swift`, or to `left` if it's about
one Mac. `./test.sh` fails until it's in one of them.
