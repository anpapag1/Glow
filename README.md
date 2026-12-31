# Glow

Plug something into your Mac and the edge of the screen lights up, on the side where the cable went in. That's the whole app. It sits in the menu bar and stays out of the way until there's something to show.

[Ελληνικά](README.el.md)

![The six ways to wake up](docs/wake.png)

## What sets it off

**Waking up.** Six ways for the desktop to come back: Silk, Ripple, Sunrise, Neon, Pixel and Aurora. Keep one, or let them take turns.

**Connecting.** Bluetooth headphones, wired headphones, USB devices, USB sticks and phones, Ethernet, and a second display, where the light runs across from one screen to the other. Most of them have a short goodbye for when you unplug.

**The battery.** Charging, 20%, 10%, and full. A full battery looks different over MagSafe than over USB-C.

![Connections](docs/connections.png)

In the settings you can click any picture to try it on your screen, change how strong and how fast everything is, and switch off whatever you don't like. Glow keeps quiet during full-screen films and games. If Reduce Motion is on in macOS, you get a soft glow at the notch and no movement.

## Installing

You need macOS 14 or later, on Apple silicon or Intel.

1. Download [Glow-0.0.1.dmg](https://github.com/anpapag1/Glow/releases/latest), open it and drag Glow to Applications.
2. Open it. This build isn't notarized by Apple, so on any Mac but the one that built it, macOS will refuse the first time. Go to System Settings › Privacy & Security, scroll down and choose **Open Anyway**.
3. The settings open by themselves the first time. After that they're in the menu bar.

To remove it, quit Glow and drag it to the Bin.

## Privacy

Glow never goes online and asks for no permissions. It listens to what macOS already announces about power, USB, sound, network links and displays, and all it saves is your settings.

## Good to know

- Left or right is known for certain only on MacBook Airs and the 2021 MacBook Pros. On other Macs the light comes from both sides, or from the middle.
- Phones that share photos over USB count as storage, so they get the USB stick effect.
- For a few seconds after waking, Glow ignores USB and Ethernet, because docks drop out in sleep and come back by themselves.
- Drawing over the lock screen and spotting full-screen apps rely on parts of macOS that Apple doesn't document. If a future version changes them, those two features may stop working. It also means Glow can't go on the Mac App Store.
- This is 0.0.1. The low, critical and full battery effects and the second display have been tested with made-up readings, not yet with the real thing.

## Building it

You need Xcode or its command line tools. There's no project file.

```sh
./build.sh      # build/Glow.app
./test.sh       # draws every effect off screen and checks it
./release.sh    # tests, builds, and packs dist/Glow-<version>.dmg
```

The effects are one Metal shader in `src/LivingLight.swift`, with their timing in `LightScore` just below it. After changing one, `build/tools/Glow.app/Contents/MacOS/Glow --timings` prints how long each effect lasts and how much light it gives, which is how they're kept even.

`release.sh` explains at the top how to sign and notarize with your own Developer ID.

## Thanks

The light engine and several of the effects come from [Veylit](https://github.com/code-savan/veylit), a much bigger app that does a lot more around the notch. Glow keeps the light and adds its own. Both are under the [MIT license](LICENSE).
