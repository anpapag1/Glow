# Roadmap

What Glow does today, and where it's going. No dates: things ship when they're good. If you want something that isn't here,
[open an issue](https://github.com/anpapag1/Glow/issues).

## What we have

**0.0.1**

- [x] Six ways to wake up, one of them or all in turn
- [x] Effects for Bluetooth, headphones, USB devices, drives, Ethernet and a second display, most with a goodbye when you unplug
- [x] Effects for charging, 20%, 10% and full, with MagSafe and USB-C told apart
- [x] Light from the side the cable went in, on MacBook Airs and 2021 MacBook Pros
- [x] Settings with live previews, strength, speed, and a switch for every effect
- [x] Quiet in full screen, and a soft glow instead of movement with Reduce Motion
- [x] English and Greek, Apple silicon and Intel
- [x] A DMG and a Homebrew install
- [x] Tests that draw every effect and check its length, its strength and that nothing stays on the screen

**0.1.0**

- [x] Change any effect: its colours, strength and speed, or which effect plays
- [x] Effects made by anyone, as a folder with two small files, with their own colours and sliders in Settings
- [x] Every added effect is checked first: how heavy it is, whether it flashes, whether it goes away at the end
- [x] The preview follows the file as you save it, and mistakes come with their line
- [x] An MCP server and a ready prompt, so an AI can [design effects and change settings](docs/ai.md)
- [x] [Rules](docs/rules.md): an effect for one app, window or device, a keyboard shortcut, the sound output, the camera, the microphone, the internet, a VPN, Low Power Mode, heat, Caps Lock, a time, or a signal from a script or Shortcuts
- [x] Rules ready to add with one click, one of them for when Claude Code finishes or needs an answer
- [x] A pause for an hour or until morning
- [x] A welcome the first time, undo for a deleted rule, and the last light in the menu
- [x] Much lighter: it sleeps until macOS has news, and gives back what the settings took when they close
- [x] Three more effects, a starter and a [guide](docs/making-effects.md)

**0.1.1**

- [x] A hole closed: an added effect could be written to read a file on your Mac when Glow compiled it. I found no way for it to send
      anything out
- [x] Flashing looked for with the cable on either side and on a display too
- [x] A pause that ends on time after sleep, and a clock set back no longer keeps Glow quiet
- [x] An older Glow keeps the rules and colours that a newer one saved
- [x] Opening several effects at once adds all of them
- [x] Settings that VoiceOver can read out

**0.1.2**

- [x] [Quiet](docs/quiet.md) during calls, and between two hours of the day, both off until you turn them on
- [x] [The screen you want](docs/displays.md): the Mac's own, the one in use, or every one
- [x] On a screen without a notch the light melts into the top edge, where there used to be a bright bar
- [x] Added effects can tell whether there's a notch

**0.1.3**

- [x] One light when Claude Code is done and [another until you answer it](docs/rules.md#claude-code), with a colour for each project.
      Codex and Gemini CLI can send the same
- [x] Actions for Apple's Shortcuts: play an effect, send a signal, pause and resume
- [x] [A timer](docs/timer.md) without numbers: a faint line round the edge that gets shorter
- [x] Focus rounds, with one light for work and another for a break
- [x] [A line for a job that runs](docs/progress.md): a build, a render, a script or an AI
- [x] Breaks that start again after you've been away, and that you can put off for five minutes

**0.1.4**

- [x] [Battery](docs/battery.md) warnings at the levels you choose, and a light when an Apple mouse, keyboard or trackpad is running out
- [x] [Palettes](docs/palettes.md): all of Glow in your colours with one click, or in the accent colour of your Mac
- [x] [Everything you've set up in one file](docs/settings-file.md), to keep or to open on another Mac
- [x] Rules for the language you're typing in, and for a disk that's filling up
- [x] Three more effects: Frost, Meadow and Blinds

## What we want

### Next: tried on real hardware

These work with made-up readings and still need the real thing.

- [ ] A second display, on each side and above
- [ ] MagSafe and USB-C chargers, and a battery that really gets to 20%, 10% and full
- [ ] A full-screen film, to see that Glow stays quiet
- [ ] A Mac without a notch

### Later

- [ ] The right side on more MacBook Pros than the 2021 ones
- [ ] A list of effects people have made
- [ ] Notarization by Apple, so the DMG opens without a trip to System Settings. It costs $99 a year, so it waits until enough people
      use Glow

## What we don't

- **More things in the notch.** Other apps do that well. Glow is only the light.
- **Accounts, analytics or anything online.**
- **The Mac App Store.** Drawing over the lock screen needs parts of macOS that aren't allowed there.
