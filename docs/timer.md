# The timer

A timer you can see out of the corner of your eye. A thin, faint line of light runs round the edge of the screen and gets shorter on both
sides, towards the notch or the top middle, as the time runs out. When it's over, an effect plays.

Start it from Glow's icon in the menu bar, under **Timer**: 5, 10, 25 or 50 minutes, or a length of your own, such as `1h30m`. While it runs
the menu says how much is left, and there you can add 5 minutes or stop it. There is one timer at a time.

In **Settings › Timer & progress** you can change the effect at the end like any other: its colours, strength and speed, another effect, or none. The
line takes its colour and strength from there too. In its last minute it gets a little warmer; for timers under five minutes, that's the
last fifth. A switch hides the line and leaves only the effect at the end.

## Focus rounds

**Timer › Focus rounds** runs work and breaks in turn: 25 minutes of work, 5 of break, and after four rounds a break of 15. The lengths and the
number of rounds are in **Settings › Timer & progress**.

A break and the return to work are hard to mix up. When a **break** begins, a wide green light wells up slowly from the bottom of the screen,
and the line is green until it's over. When **work** begins, two thin blue lights run quickly up to the notch, and the line is blue. Each has a
card of its own in the settings, where you can change its colours or pick another effect; the line takes its colour and strength from it. With
Reduce Motion both are a soft glow at the notch, warm for a break and cool for work.

The menu says what it is now, which round, and what comes next. There you can add 5 minutes, skip to the next part, or stop. After the long
break the rounds stop by themselves, with the timer's own effect, unless you've turned on *Go on after the long break*.

- **A round of work never starts without you.** When a break is over, the light plays, and the time runs from the moment you touch the
  Mac. If it's locked or asleep, or you haven't touched it for a while, both wait for you. Coming back later than a minute after the light,
  you see it again.
- **A break starts on time even if you've already left,** because being away is resting. Come back in the middle of it and the light plays
  then; come back after it and the next round begins.
- **In full screen** the line and the lights are hidden, so the next part waits. You go on working, and the break is whole when it comes.
  If you work in full screen, turn off *Quiet in full screen* in **Settings › Quiet**.
- **While Glow is paused** a round of work can end and its break can pass, but no new round begins.
- **After an hour of waiting** the rounds are over, and nothing plays. Yesterday's rounds don't go on in the morning.
- **If you change the lengths while they run,** the part you're in keeps its own, and the new ones hold from the next.
- **Rules that play every so often,** such as a reminder to take a break, say nothing during a break of the rounds or in the last minute before it, and count
  from its end.

There is one timer at a time: starting a plain one ends the rounds, and the other way round.

To know whether you're back, Glow asks macOS how long ago the Mac was last touched: once when a break ends, and then every five seconds until
you touch it, for an hour at most and only while the screen can be seen. It learns how long ago, not which key or where.

## When you don't see it

- **In full screen, while the Mac is locked, or while Glow is paused** the line goes away and the timer goes on. If you've turned off
  *Quiet in full screen*, the line stays there as well.
- **In a call, and in the quiet hours**, the timer goes on as always: you asked for it.
- **If the time runs out then, or while the Mac sleeps,** the effect plays once when you're back, as long as that's within 10 minutes. After that
  it's old news and nothing plays.
- **If you quit Glow,** the timer goes on, and the same holds when you open it again. Setting the clock doesn't change how much is left.

## From a script

```sh
/Applications/Glow.app/Contents/MacOS/Glow --timer 25m
/Applications/Glow.app/Contents/MacOS/Glow --timer +5m
/Applications/Glow.app/Contents/MacOS/Glow --timer stop
/Applications/Glow.app/Contents/MacOS/Glow --timer rounds
/Applications/Glow.app/Contents/MacOS/Glow --timer skip
```

`rounds` starts focus rounds from the first, and `skip` goes to their next part.

A length is written like `25m`, `1h30m` or `90s`, from 10 seconds to 24 hours; a number alone is minutes. A new timer takes the place of the
one that's running. The command prints nothing when it works. If it can't read the length, Glow isn't
open, or there is no timer to add to or rounds to skip in, it says so and ends with 1.

An AI can do the same with the `timer` tool: see [Glow and AI](ai.md).

## What it costs

Nothing in the line moves by itself. Glow draws the part with its end again when it has moved about four points: every five seconds for a
timer of 50 minutes, once a second for one of 5. Between two drawings nothing runs. On an
M1 Pro that takes about 0.07% of a processor core for 50 minutes, 0.2% for 5, and 4 MB of memory while the line is there.
