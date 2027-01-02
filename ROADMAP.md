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
- [x] Breaks that start again after you've been away, and that you can put off for five minutes
- [x] The charger's side is also found through a hub, where the light used to come from both

**0.2.0**

- [x] New settings, in [tabs](docs/tabs.md) you can change: waking up, connections, battery, your own, and any you make
- [x] A light of its own for the left side, the right side, going in and coming out
- [x] The charger and a full battery are set apart from each other
- [x] Rules [written as text](docs/advanced-rules.md), with conditions, several triggers and states of your own. The editor shows each
      mistake on its line
- [x] A line in the menu when [there is a new version](README.md#new-versions), off until you turn it on
- [x] An AI can arrange the tabs, set each state apart and write the same text rules

**0.2.1**

- [x] Rules for an app that [plays sound](docs/rules.md#an-apps-sound), until it stops if you like, and for one that keeps the Mac awake.
      With the first, any timer that rings can set off a light

**0.2.2**

- [x] [Scripts](docs/scripts.md) for what no rule can wait for. An AI writes one, you read it and allow it, and Glow runs it while a rule
      needs it

## What we want

### Next, for 0.3.0: a chat inside Glow

You write what you want in **Settings › AI**, and it gets made there and then: a new effect, other colours, a light of its own for one
state, a tab, a rule. Today that takes [an AI of your own](docs/ai.md) in another app.

- [ ] First, find out whether the terms of each AI allow it
- [ ] It talks to the AI app that is already on your Mac: Claude Code, Codex or Gemini CLI. Glow has no account and asks for no key
- [ ] Glow finds out which of them you have. Without any, the page stays as it is today, with the prompt to copy
- [ ] The AI gets the same tools as [over MCP](docs/ai.md#what-it-can-do), and what it makes goes through the same checks
- [ ] It can change Glow and nothing else: no files of yours, no commands. A script it writes waits for you to allow it
- [ ] What it made shows in the chat as a moving picture, with a button to play it on the screen and one to undo it
- [ ] It's off until you turn it on, and says which app you're talking to. What that app sends to its maker is up to that app

### Also next: tried on real hardware

These work with made-up readings and still need the real thing.

- [ ] A second display, on each side and above
- [ ] A full-screen film, to see that Glow stays quiet
- [ ] A Mac without a notch

### Later

- [ ] The right side on more MacBook Pros than the 2021 ones
- [ ] A list of effects people have made
- [ ] Notarization by Apple, so the DMG opens without a trip to System Settings. It costs $99 a year, so it waits until enough people
      use Glow

## What we don't

- **A timer.** There are good apps for that. One that can run a command or a shortcut can [set off a light](docs/rules.md#signals) when the
  time is up.
- **More things in the notch.** Other apps do that well. Glow is only the light.
- **Accounts, analytics or anything online.** The one exception is off until you turn it on: [asking GitHub](README.md#new-versions) if
  there is a new version.
- **The Mac App Store.** Drawing over the lock screen needs parts of macOS that aren't allowed there.
