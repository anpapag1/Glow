# Progress

A script, a build, a render or an AI tells Glow how far it is, and a thin, faint line of light fills the bottom edge of the screen from left
to right. You see it from any app, so you don't have to keep the Terminal in sight. When the job is done the line is whole, and light runs from
it up both sides of the screen. When it fails, the line turns red and breaks into pieces.

```sh
/Applications/Glow.app/Contents/MacOS/Glow --progress 40
/Applications/Glow.app/Contents/MacOS/Glow --progress done
```

| | |
|---|---|
| `--progress 40` | How much is done, from 0 to 100. `40%` and `7.5` are fine too |
| `--progress busy` | It's working and can't tell how far it is. A still, soft light in the middle of the edge |
| `--progress done` | It's over, and it went well |
| `--progress fail` | It's over, and it didn't |
| `--progress stop` | Takes the line away and plays nothing |
| `--name build` | Tells one job from another when several run at once: up to 40 letters, digits, spaces, dots and dashes |

`--progress 100` isn't the end: many tools still have something to do then. Say `done`.

The command prints nothing when it works. If Glow isn't open or the number can't be read, it says so and ends with 1. In a script that stops at
the first error, add `|| true` after it. Each call starts a small program, which takes about a tenth of a second, so call it once for every
file or every percent and not for every line of a log.

## Examples

A loop, with a percentage:

```sh
mkdir -p small
set -- *.png; all=$#; n=0
for f in "$@"; do
  sips -Z 1600 "$f" --out small >/dev/null
  n=$((n + 1))
  /Applications/Glow.app/Contents/MacOS/Glow --progress $((100 * n / all)) --name photos
done
/Applications/Glow.app/Contents/MacOS/Glow --progress done --name photos
```

A build, which doesn't know how long it takes. Nothing here can make it fail, and Ctrl-C takes the light away:

```sh
progress() { /Applications/Glow.app/Contents/MacOS/Glow --progress "$1" --name build 2>/dev/null || true; }
trap 'progress stop; exit 130' INT
progress busy
if make; then progress done; else progress fail; fi
```

A film with `ffmpeg`, which says every five seconds how much of it is ready:

```sh
progress() { /Applications/Glow.app/Contents/MacOS/Glow --progress "$1" --name film 2>/dev/null || true; }
set -o pipefail
length=$(ffprobe -v error -show_entries format=duration -of csv=p=0 in.mov)
if ffmpeg -nostdin -v error -y -i in.mov -stats_period 5 -progress pipe:1 out.mp4 | while IFS== read -r key value; do
  case $key=$value in out_time_us=[0-9]*) progress "$(awk -v t="$value" -v l="$length" 'BEGIN { p = t / l / 10000; printf "%.1f", (p > 100 ? 100 : p) }')" ;; esac
done; then progress done; else progress fail; fi
```

An AI that is [connected to Glow](ai.md) does the same with the `progress` tool. Ask it: *show in Glow how far you are*.

## Several at once

There is one line. It stays with the job that started first until that one ends, and then goes to the next. So it never jumps from one job to
another while both go on. Jobs that say `busy` wait until no job has a number to show. A failure goes before all of them for a minute.
Every job plays its effect when it ends, whether the line was its own or not; those that end together, or within five seconds, share one.

**Progress** in the menu bar menu is there while something runs, and lists all of them. Click one to hide it. The job itself goes on; you
see nothing more of it, its end included, until it starts again.

## When it goes away

- **After ten minutes without news** Glow takes it that the job died, and its light goes. If it was only slow, its next word brings it back.
  The time the Mac sleeps doesn't count.
- **A red line** stays for ten minutes, or until you hide it or the job starts again.
- **If you quit Glow,** it forgets the jobs. Each comes back with its next word.

## When you don't see it

- **In full screen, while the Mac is locked, or while Glow is paused** the line goes away, as the [timer's](timer.md) does, and comes back
  afterwards. If a job ended meanwhile, its effect plays once when you're back, within ten minutes. After that it's old news.
- **In a call, and in the quiet hours,** the line stays: it's faint and it doesn't move. The effect at the end keeps to what a signal does,
  so it waits for the end of the call, and doesn't play in the quiet hours. [More about that](quiet.md).
- **With Reduce Motion** the line is the same, and the effect is a soft glow: a warm one if the job failed.

When a timer runs too, this line moves up a little, so that you can see both.

In **Settings › Timer & progress** you can change the effect at the end, and with it the colour and strength of the line, or turn either of
them off. A failure stays red whatever you choose.

## What others can see and do

Any program on your Mac can read what a job says, which is the number and the name, and any program can send one. So don't put anything in a
name that should stay private. All a program can do with it is draw this line and play this effect, at most once in five seconds, and
Glow keeps ten jobs at a time.

## What it costs

Nothing in the line moves by itself, and between two updates nothing runs. Glow draws only the piece with the line's end again, at most once a
second however often a script calls. On an M1 Pro an update every two seconds takes about 0.1% of a processor core, and a script that calls
a hundred times a second about 1%, with 4 MB of memory while the line is there. The calls themselves cost the script more than that.
