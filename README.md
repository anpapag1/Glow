<p align="center">
  <img src="docs/images/banner.png" alt="Glow" width="100%">
</p>

# Glow — Light at the edge of your Mac

![Swift](https://img.shields.io/badge/Swift-AppKit_+_SwiftUI-F05138?style=flat&logo=swift&logoColor=white)
![Metal](https://img.shields.io/badge/Metal-one_shader-0A84FF?style=flat&logo=apple&logoColor=white)
![macOS](https://img.shields.io/badge/macOS-14%2B-000000?style=flat&logo=macos&logoColor=white)
![Universal](https://img.shields.io/badge/Universal-Apple_silicon_+_Intel-5E5CE6?style=flat)
[![Download](https://img.shields.io/github/v/release/anpapag1/Glow?style=flat&label=Download&color=FF3D9A)](https://github.com/anpapag1/Glow/releases/latest)
![License](https://img.shields.io/badge/License-MIT-purple?style=flat)

[Ελληνικά](README.el.md)

<p align="center">
  <img src="docs/images/wake.webp" alt="Silk, Ripple, Sunrise, Neon, Pixel and Aurora playing side by side" width="100%">
</p>

---

I had an app that did a hundred things around the notch, and I kept it for one of them: the light that ran along the edge of the
screen when the Mac woke up or started charging. Everything else was in the way.

So I kept the light and threw out the rest. Then I wanted it for the USB port, for headphones, for the network cable. Glow is what
came of that. You plug something in, and the edge of the screen answers from the side where the cable went in.

---

## Overview

Glow is a small menu bar app. It has no Dock icon and draws nothing until something happens; then a short piece of light runs along
the edge of the screen and it goes quiet again. Clicks go straight through it.

Every effect is drawn live by one Metal shader. The pictures on this page aren't mock-ups: the app renders them itself, with the
same code that draws on your screen.

---

## Features

**Six ways to wake up:** Silk, Ripple, Sunrise, Neon, Pixel and Aurora. Keep one, or let them take turns.

**It knows the side:** on a MacBook Air or a 2021 MacBook Pro, the light starts from the side you plugged into. On other Macs it
comes from both sides, or from the middle.

**Each connection has its own look:** a circuit for a USB device, blocks of data for a drive, packets for Ethernet, a shaking string
for headphones.

**A second display:** the light travels round your screen, crosses over where the two meet, and carries on across the new one.

**The battery:** a line that shrinks at 20% and again at 10%, and a lap of green when it's full. MagSafe and USB-C get different ones.

**Your pace:** set how strong and how fast everything is, switch off any single effect, and click a picture to try it on your screen.

**Manners:** it stays quiet during full-screen films and games, and with Reduce Motion on you get a soft glow and no movement.

**Private:** it never goes online and asks for no permissions. All it saves is your settings.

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

### Settings

| Waking up | Connections |
|---|---|
| ![Waking up](docs/images/settings-wake.png) | ![Connections](docs/images/settings-connections.png) |

| Battery | General |
|---|---|
| ![Battery](docs/images/settings-battery.png) | ![General](docs/images/settings-general.png) |

---

## Install

1. Download the DMG from the [latest release](https://github.com/anpapag1/Glow/releases/latest), open it and drag Glow to Applications.
2. Open Glow. It isn't notarized by Apple, so macOS will block it the first time. Go to **System Settings › Privacy & Security**,
   scroll down and choose **Open Anyway**.
3. The settings open by themselves the first time. After that they're in the menu bar.

To remove it, quit Glow and drag it to the Bin.

---

## Good to know

- For a few seconds after waking, Glow ignores USB and Ethernet, because docks drop out in sleep and come back by themselves.
- Drawing over the lock screen and spotting full-screen apps rely on parts of macOS that Apple doesn't document. A future version
  could break those two.
- This is an early version. The battery warnings, the full battery and the second display have been tested with made-up readings, not
  yet with the real thing. If one looks wrong, please open an issue.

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
| `src/Settings.swift` | The settings window and its live previews |
| `src/Tests.swift` | What `test.sh` checks |

After changing an effect, run `build/tools/Glow.app/Contents/MacOS/Glow --timings`. It prints how long each one lasts and how much
light it gives, which is how they're kept even. To sign and notarize with your own Developer ID, see the top of `release.sh`.

---

## Credits

The light engine and several of the effects come from [Veylit](https://github.com/code-savan/veylit), the app I started from. If you
want the notch to do more than glow, go and look at it.

## License

[MIT](LICENSE), for Veylit's code and for Glow's.
