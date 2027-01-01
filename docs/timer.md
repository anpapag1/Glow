# The timer

A timer you can see out of the corner of your eye. A thin, faint line of light runs round the edge of the screen and gets shorter on both
sides, towards the notch or the top middle, as the time runs out. When it's over, an effect plays.

Start it from Glow's icon in the menu bar, under **Timer**: 5, 10, 25 or 50 minutes, or a length of your own, such as `1h30m`. While it runs
the menu says how much is left, and there you can add 5 minutes or stop it. There is one timer at a time.

In **Settings › Timer & progress** you can change the effect at the end like any other: its colours, strength and speed, another effect, or none. The
line takes its colour and strength from there too. In its last minute it gets a little warmer; for timers under five minutes, that's the
last fifth. A switch hides the line and leaves only the effect at the end.

## When you don't see it

- **In full screen, while the Mac is locked, or while Glow is paused** the line goes away and the timer goes on. If you've turned off
  *Pause in full screen*, the line stays there as well.
- **In a call, and in the quiet hours**, the timer goes on as always: you asked for it.
- **If the time runs out then, or while the Mac sleeps,** the effect plays once when you're back, as long as that's within 10 minutes. After that
  it's old news and nothing plays.
- **If you quit Glow,** the timer goes on, and the same holds when you open it again. Setting the clock doesn't change how much is left.

## From a script

```sh
/Applications/Glow.app/Contents/MacOS/Glow --timer 25m
/Applications/Glow.app/Contents/MacOS/Glow --timer +5m
/Applications/Glow.app/Contents/MacOS/Glow --timer stop
```

A length is written like `25m`, `1h30m` or `90s`, from 10 seconds to 24 hours; a number alone is minutes. A new timer takes the place of the
one that's running. The command prints nothing when it works. If it can't read the length, Glow isn't
open, or there is no timer to add to, it says so and ends with 1.

An AI can do the same with the `timer` tool: see [Glow and AI](ai.md).

## What it costs

Nothing in the line moves by itself. Glow draws the part with its end again when it has moved about four points: every five seconds for a
timer of 50 minutes, once a second for one of 5. Between two drawings nothing runs. On an
M1 Pro that takes about 0.07% of a processor core for 50 minutes, 0.2% for 5, and 4 MB of memory while the line is there.
