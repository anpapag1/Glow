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

## What we want

### Next: 0.0.2, tried on real hardware

These work with made-up readings and still need the real thing.

- [ ] A second display, on each side and above
- [ ] MagSafe and USB-C chargers, and a battery that really gets to 20%, 10% and full
- [ ] A full-screen film, to see that Glow stays quiet
- [ ] A Mac without a notch

### Then: 0.1.0, effects made by anyone

An effect becomes a folder with two files: `effect.json` (name, author, colour, length, when it plays) and `effect.metal` (one function
that says what colour each point of the screen is). A trial showed that Glow can load one in about 12 ms.

- [ ] Drop a folder on the settings and it shows up as a card next to the built-in ones
- [ ] Choose which effect plays for each kind of connection
- [ ] Check every effect before accepting it: how heavy it is, how bright, whether it flashes; and always fade it out at its end
- [ ] Say which line is wrong when an effect doesn't compile
- [ ] Redraw the preview when the file is saved, so making one is quick
- [ ] Two examples and a short guide

### Later

- [ ] The right side on more MacBook Pros than the 2021 ones
- [ ] An effect for joining a Wi-Fi network
- [ ] A list of effects people have made
- [ ] Notarization by Apple, so the DMG opens without a trip to System Settings. It costs $99 a year, so it waits until enough people
      use Glow

## What we don't

- **More things in the notch.** Other apps do that well. Glow is only the light.
- **Accounts, analytics or anything online.**
- **The Mac App Store.** Drawing over the lock screen needs parts of macOS that aren't allowed there.
