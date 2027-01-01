# More than one display

With another display connected, **Settings › General** has a row called **Show the light on**:

| Choice | `show_on` | Where the light plays |
|---|---|---|
| The Mac's own screen | `own` | Where it always has. On a Mac without a screen of its own, or with its lid closed, that's the main display |
| The screen in use | `pointer` | The one with the pointer when the effect starts |
| Every screen | `all` | All of them, started together |

An AI changes it with `show_on` in `change_settings`. The row goes away when there's only one display, unless you have chosen something
other than the Mac's own.

It holds for connections, the battery, your rules and the effects of the timer, the focus rounds and a job. The timer's line and the line of a
job's progress stay on the Mac's own screen. Waking up, the lock screen and the light that crosses over to a new display are about
the Mac itself, so they stay as they are.

## What is different on a display

- There's no notch, so the light runs into the middle of the top.
- The ports are on the Mac. On a display beside it, a cable's light comes from the edge nearest the Mac; on one above or below, from both
  sides or from the middle. The same goes when the lid is closed, because then nobody knows where the Mac stands.
- The MagSafe effect starts at the plug, in the corner of the Mac. Displays get the lap of green up both sides instead.
- With **Quiet in full screen** on, a film keeps its own display quiet and the others still play. This needs **Displays have separate Spaces**
  in macOS, which is on unless you changed it; without it, one app in full screen quiets them all.
- If a display is unplugged while the light is on it, the others finish what they were playing.

So far this has been tested with made-up displays only. If something looks wrong on yours, please
[open an issue](https://github.com/anpapag1/Glow/issues).
