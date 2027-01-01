# The battery

Everything here is in **Settings › Battery**. Each card has its own switch, and the sliders button changes its effect and colours.

## Levels

| | To begin with | You can choose |
|---|---|---|
| Low | 20% | 10, 15, 20, 25, 30, 40 or 50% |
| Very low | 10% | 5, 10, 15, 20 or 25%, always under Low |
| Full | 100% | 80, 85, 90, 95 or 100% |

Each one plays once on the way there, and again after the battery has gone the other way by a few percent. Choosing a level the battery
is already past plays nothing now; it counts from the next time.

**If you charge to a limit**, such as the Charge Limit of macOS, set Full to the same number. macOS doesn't call a battery full when it
stops at a limit, so with Full at 100% there would be no light. It can also stop a few percent early, so Glow counts it as full when the
charging stops within 3% of the number you chose.

## Mouse and keyboard

When an Apple mouse, keyboard or trackpad falls to 15%, two short lines play at the bottom of the screen. The first line of Glow's menu
says which one it was, for example *Magic Mouse, 12%*. It plays once until you charge it, and not while it's on its cable. If it was
already that low when Glow opened, it stays quiet, as it does for the Mac's own battery.

Glow reads what the device has told macOS, which needs no permission. macOS sends no news when that number changes, so Glow looks every 15
to 20 minutes, and only while such a device is connected and the card is on. It also looks when one connects and when the Mac wakes.

Mice and keyboards from others are included only if macOS shows their battery in the same place. Headphones aren't
included: Apple offers apps no way to read their battery without the Bluetooth permission, and Glow doesn't ask for it.

To see what Glow sees, build it with `./build.sh tools` and run `build/tools/Glow.app/Contents/MacOS/Glow --list`.
