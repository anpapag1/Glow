<p align="center">
  <img src="docs/images/banner.png" alt="Glow" width="100%">
</p>

I recently bought a new MacBook and went looking for things to put on it. That's how I stumbled upon
[Veylit](https://github.com/code-savan/veylit). It looked very nice, and I loved the animations and all the effects.

The problem was the notch. [Vorssaint](https://github.com/vorssaint/vorssaint-utils) already takes care of mine, and that made
Veylit hard to use next to it. But Veylit is open source under the MIT license, so I could take the light engine I loved so much and
give it a project of its own.

Glow is that project. It has some of the animations from Veylit and adds some of its own. The light knows which side the cable went
in, every kind of device gets its own effect, and the battery has a few too. It makes connecting something to your Mac fun.

# Glow — Light at the edge of your Mac

![Swift](https://img.shields.io/badge/Swift-AppKit_+_SwiftUI-F05138?style=flat&logo=swift&logoColor=white)
![Metal](https://img.shields.io/badge/Metal-live_effects-0A84FF?style=flat&logo=apple&logoColor=white)
![macOS](https://img.shields.io/badge/macOS-14%2B-000000?style=flat&logo=macos&logoColor=white)
![Universal](https://img.shields.io/badge/Universal-Apple_silicon_+_Intel-5E5CE6?style=flat)
[![Download](https://img.shields.io/github/v/release/anpapag1/Glow?style=flat&label=Download&color=FF3D9A)](https://github.com/anpapag1/Glow/releases/latest)
![License](https://img.shields.io/badge/License-MIT-purple?style=flat)

<p align="center">
  <img src="docs/images/wake.webp" alt="Silk, Ripple, Sunrise, Neon, Pixel and Aurora playing side by side" width="100%">
</p>

---

## Install

**With Homebrew:**

```sh
brew install --cask anpapag1/tap/glow
```

Type the whole name. Glow has its own tap and isn't in Homebrew's main list, so a search for "glow" finds other apps that only sound
like it.

Glow isn't notarized by Apple, so the cask removes macOS's download flag and it opens right away. That also means macOS doesn't check
it first; the source is all here if you'd rather look or build it yourself. Update with `brew upgrade --cask glow`.

**With the DMG:**

1. Download it from the [latest release](https://github.com/anpapag1/Glow/releases/latest), open it and drag Glow to Applications.
2. Open Glow. macOS will block it the first time. Go to **System Settings › Privacy & Security**, scroll down and choose
   **Open Anyway**.

A short welcome opens the first time, with a switch for opening Glow at login. After that everything is in the menu bar, which also
says what the last light was. To remove Glow, quit it and drag it to the Bin, or run `brew uninstall --cask glow`. Add `--zap` and your
settings and added effects go too.

### New versions

Glow can tell you when there is one. It's off until you turn on **Tell me about new versions**, in the welcome or in **Settings ›
General**. Then, when Glow opens or the Mac wakes up, and at most once a day, it sends one request to
`https://api.github.com/repos/anpapag1/Glow/releases/latest`. **Check now** sends the same one when you press it, also with the switch
off.

The request says that it comes from "Glow", and nothing about you, your Mac or your version. GitHub sees your IP address, as any site
does. Of the answer Glow keeps only the version's number.

If it's newer than yours, the menu gets one more line, which copies the Homebrew command or opens the release's page. Glow downloads and
installs nothing by itself.

---

## Overview

Plug something in, open the lid, press a shortcut, and a short piece of light runs along the edge of the screen. A second or two later
it's gone. Clicks go straight through it, so it never gets in your way.

Glow lives in the menu bar and has no Dock icon. It doesn't keep checking for things: it sleeps until macOS says that something
happened. The exceptions are rules about Caps Lock and breaks, if you make them. At rest on my MacBook it uses about 0.02% of the
processor and 16 MB of memory.

Every effect is drawn live on the graphics card. The pictures on this page aren't mock-ups: the app renders them itself, with the
same code that draws on your screen.

---

## Features

**Six ways to wake up:** Silk, Ripple, Sunrise, Neon, Pixel and Aurora. Keep one, or let them take turns.

**It knows the side:** on a MacBook Air or a 2021 MacBook Pro, the light starts from the side you plugged into. On other Macs it
comes from both sides, or from the middle.

**Each connection has its own look:** a circuit for a USB device, blocks of data for a drive, packets for Ethernet, a shaking string
for headphones.

**A second display:** the light travels round your screen, crosses over where the two meet, and carries on across the new one.

**On the screen you want:** with a second display connected, the light can play on the Mac's own screen, on the one you're using, or on
every one. [How that works](docs/displays.md).

**The battery:** a line that shrinks at 20% and again at 10%, and a lap of green when it's full. MagSafe and USB-C get different ones.

**With a notch or without:** the light runs into the notch. On a Mac or a display that has none, it melts into the top edge instead.

**Your pace:** set how strong and how fast everything is, switch off any single effect, and click a picture to try it on your screen.

**Yours to change:** open any effect and give it other colours, its own strength and speed, or a different effect altogether. The
preview follows as you go. A cable on the left can look different from one on the right, and going in different from coming out.
[Tabs and states](docs/tabs.md).

**Your own rules:** play an effect when an app opens or shows its window, when you press a shortcut, when you connect one certain
device, when sound moves to other headphones, when the internet drops, every 50 minutes, or when a script, Apple's Shortcuts or
Claude Code sends a signal. A few are ready to add with one click. [How rules work](docs/rules.md). Or write one as text, with
conditions and states of your own: [the format](docs/advanced-rules.md). For anything else, your AI can
write a [script](docs/scripts.md) that Glow runs once you have read and allowed it.

**Your AI agents:** one light when Claude Code is done, and another when it needs you, which comes back every half a minute until you
answer. Codex and Gemini CLI can send the same. [Set it up](docs/rules.md#claude-code).

**In Shortcuts:** play an effect, send a signal to a rule, or pause Glow, from Apple's Shortcuts, Siri or Spotlight.
[The actions](docs/rules.md#triggers-of-your-own-with-shortcuts).

**Breaks that notice you:** step away for five minutes and the count starts again when you're back. If a reminder comes at a bad moment,
put it off for five minutes from the menu bar. [More about breaks](docs/rules.md#breaks).

**Effects by anyone:** drop in one that someone else made, or write your own in a few lines. Fireflies, Tide and Curtain come with Glow.

**Or ask an AI:** say what you'd like, copy the prompt and paste it to your AI. It can also connect by MCP, and change your settings.
[An example](#ask-an-ai).

**Manners:** it stays quiet during full-screen films and games, and with Reduce Motion on you get a soft glow and no movement. Pause it
from the menu bar for an hour or until morning, and it comes back by itself.

**Quiet when you're busy:** if you like, it holds back while an app uses the camera or the microphone, and between two hours of the day.
A low battery still shows in a call. [What plays and what waits](docs/quiet.md).

**Private:** it asks for no permissions, and all it saves is your settings, your rules, and the effects and scripts you add. It doesn't go
online unless you turn on **Tell me about new versions** or press **Check now**. [What that sends](#new-versions). A
[script](docs/scripts.md) you allow is a program of its own, and does whatever it says.

---

## The effects

### Connecting

<p align="center">
  <img src="docs/images/connections.webp" alt="Bluetooth, headphones, USB device, USB stick, Ethernet and external display" width="100%">
</p>

The second part of the loop is what you see when you unplug. Phones that share photos count as storage, so they get the USB stick.

### Battery

<p align="center">
  <img src="docs/images/battery.webp" alt="Charging, low, very low and full" width="80%">
</p>

### Your own

| Make it yours | Add more |
|---|---|
| ![One effect, with its colours, strength and speed](docs/images/settings-customise.png) | ![More effects](docs/images/settings-effects.png) |

An effect is a folder with two small files, and Glow draws it again each time you save. The [guide](docs/making-effects.md) has all of
it. Glow looks over every effect before accepting it, and turns away the ones that are too heavy or that flash. An effect can only draw:
it can't read files, use the network or see your screen.

### Ask an AI

Don't want to write code? In **Settings › AI**, write what you'd like under **What should it make?**, click **Copy prompt** and paste
it to an AI that can run commands on your Mac, such as Claude Code. This is the kind of thing you can ask for:

> When Claude Code finishes, throw a cable out of each side of the screen with current running through it. Let it fall with gravity,
> then reel it back in.

The AI writes the effect, looks at pictures of it, improves it, adds it to Glow and makes the rule that plays it. Then you can change its
colours and sliders yourself, or ask for something else. Glow has an MCP server inside it too, if you'd rather connect your AI for good.
[How to connect one](docs/ai.md).

### Rules

<p align="center">
  <img src="docs/images/settings-rules.png" alt="Rules: a break every 50 minutes, a finished build, the camera, one certain drive" width="60%">
</p>

### Settings

| Waking up | Connections |
|---|---|
| ![Waking up](docs/images/settings-wake.png) | ![Connections](docs/images/settings-connections.png) |

| Battery | General |
|---|---|
| ![Battery](docs/images/settings-battery.png) | ![General](docs/images/settings-general.png) |

---

## Good to know

- For a few seconds after waking, Glow ignores USB and Ethernet, because docks drop out in sleep and come back by themselves.
- Drawing over the lock screen and spotting full-screen apps rely on parts of macOS that Apple doesn't document. A future version
  could break those two. Rules about an app's window use something similar, but fall back to looking for themselves if it stops working.
- This is an early version. The battery warnings, the full battery and the second display have been tested with made-up readings, not
  yet with the real thing. Rules for Low Power Mode and heat, and Glow on an Intel Mac, still need someone to try them. If something
  looks wrong, please [open an issue](https://github.com/anpapag1/Glow/issues).

---

## Build it yourself

You need Xcode or its command line tools. There's no project file.

```sh
./build.sh            # build/Glow.app
./test.sh             # draws every effect off screen and checks it
./release.sh          # tests, builds and packs dist/Glow-<version>.dmg
./tools/pictures.sh   # makes the pictures on this page again
```

| Where | What |
|---|---|
| `src/LivingLight.swift` | The shader, the timing of each effect (`LightScore`) and the windows they're drawn in |
| `src/USB.swift`, `Wired.swift`, `Headphones.swift`, `Displays.swift`, `Battery.swift` | Noticing that something happened |
| `src/Effect.swift` | The list of effects, and what each card plays |
| `src/Settings.swift`, `TabPages.swift`, `Customizer.swift`, `Parts.swift` | The settings window and what its pages are made of |
| `src/Triggers.swift`, `Board.swift` | What sets a light off and the states it has, and the tabs they're shown in |
| `src/Preview.swift` | The live previews in the settings |
| `src/Pause.swift` | Switching the effects off for a while |
| `src/Updates.swift` | Asking GitHub if there is a new version |
| `src/Look.swift` | How someone has changed an effect |
| `src/Plugins.swift` | Effects made by others: reading them, checking them, keeping them |
| `src/Rules.swift`, `Senses.swift`, `Watchers.swift`, `RulesPage.swift` | Playing an effect when something else happens |
| `src/Steps.swift`, `StepsPage.swift` | Rules written as text: reading them, and the editor |
| `src/MCP.swift` | The tools an AI uses, and the prompt to copy |
| `effects/` | The ones that come with Glow, and the one new effects start from |
| `src/Tests.swift` | What `test.sh` checks |

After changing an effect, run `build/tools/Glow.app/Contents/MacOS/Glow --timings`. It prints how long each one lasts and how much
light it gives, which is how they're kept even. To sign and notarize with your own Developer ID, see the top of `release.sh`.

---

## What comes next

A chat inside Glow that makes what you ask for, and trying everything on more Macs. The [roadmap](ROADMAP.md) has the rest.

---

## Credits

The light engine and some of the animations come from [Veylit](https://github.com/code-savan/veylit). Glow wouldn't exist without it.
If you want the whole notch experience, go and look at it.

## License

[MIT](LICENSE), for Veylit's code and for Glow's.
