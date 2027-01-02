# Scripts

A script lets a rule wait for something Glow can't see by itself: a folder that got a file, a disk that is almost full,
a state of another app that shows up in a command. Usually an AI writes it for you. Glow runs it, ends it and starts it
again, so there is nothing to install or to start with the Mac.

**Nothing runs until you allow it.** Open **Settings › Rules**, read the script and press **Allow**. A script can do
anything you can do on your Mac: read and delete files, go online. Allow it if you know where it came from. No AI tool can
press that button for you, and the button works only once you have opened the code. If its text, name or description changes,
it stops and asks again.

The button guards against a script you haven't looked at, and against an AI that has only Glow's tools. An AI that can already
run commands on your Mac doesn't need Glow to do harm.

## What a script does

It is one text file that stays running and writes a word on a line of its own:

- `on` when what it waits for begins
- `off` when it ends

Anything else it writes is kept as notes, which you can read in the settings. Here is one that says when a drive called
Backup is there:

```zsh
#!/bin/zsh
# on while the drive "Backup" is mounted
was=off
while true; do
  [[ -d /Volumes/Backup ]] && now=on || now=off
  [[ $now != $was ]] && echo $now
  was=$now
  sleep 5
done
```

A rule can wait for it: **New rule › A script says so**. It can play when it begins, when it ends or both, and with
**Until it stops** it plays again every 30 seconds until the script writes `off`. In a [rule written as text](advanced-rules.md)
it is `{ "script": "backup-drive" }`, with the same conditions as anything else.

## For whoever writes one

- **First look for a ready kind.** An app opening, playing sound or keeping the Mac awake, a device, a network and a time of
  day need no script, and cost less.
- Write it in zsh, which every Mac has. Python and Swift are missing on a Mac without Apple's developer tools, and starting
  them there opens a window that asks to install them.
- Write a word only when something **changes**. What is already so when it starts is not news: begin from it, unless the
  person asked to be told. `on` twice in a row counts once; for something that only happens, write `on` and then `off`.
- Ask rarely. Every five seconds is usually enough. Sleep between looks; never loop without a pause. Glow shows what a
  script costs, warns over 5% of a processor core and stops one that writes without end.
- Don't use anything that needs a permission of macOS: reading the screen, controlling another app, the calendar, the
  contacts, or the folders Documents, Desktop and Downloads. macOS would ask in Glow's name.
- It starts with a short `PATH` (`/usr/bin`, `/bin`, `/usr/sbin`, `/sbin` and Homebrew's), in your home folder, and without
  your shell's settings. Nothing comes in on its input.
- Plain text only: nothing invisible, no unusual spaces and no right-to-left letters. A script with them is not saved.
- Keep it short and plain, so that the person can read it before allowing it. Up to 400 lines and 20 KB.

## When it runs

While a rule that is on waits for it, and the effects aren't paused. It ends when Glow quits, together with whatever it
started. Something a script puts out of its own process group (`setsid`, `set -m`) can be left behind if Glow or the script
ends by itself. If it ends by itself, Glow starts it again; after three times in a minute it stays off, and the settings show what
it last said. A locked Mac, full screen and quiet hours hold its rules back as they do any rule.

To take one back: in its card, **⋯ › Stop allowing it**, or **Delete**.
