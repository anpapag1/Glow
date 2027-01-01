# Rules

A rule plays an effect when something happens. Make one in **Settings › Rules › New rule**; after **Next** you choose its
effect and colours, and the sliders button brings you back to them later. Under **Ideas** there are a few ready to add.

| When | |
|---|---|
| App | One app opens or closes, one that lives in the menu bar too |
| App's window | An app shows its window after having none, or hides it. For apps that are always running and come when you call them, such as a launcher. A window has to be at least 240 × 50 points, so small signs and menus don't count |
| App in front | An app comes to the front or leaves it |
| Keyboard shortcut | You press it, in any app. It needs ⌃ or ⌥, or a function key |
| One device | A certain USB device or Bluetooth headphones, connected or disconnected. It takes the place of the usual effect for that device |
| Sound output | Sound moves to another device: any, or the one you choose |
| Camera, Microphone | An app starts or stops using one |
| Internet | The Mac loses its connection or gets it back, by Wi‑Fi or cable. It can't tell when the router is fine and the provider isn't |
| Wi‑Fi, VPN | It connects or drops |
| Low Power Mode | It comes on or goes off |
| Heat | macOS starts to slow the Mac down to cool it, or stops |
| Caps Lock | It comes on or goes off. Glow has to keep checking this one, which takes about 0.1% of a processor core while you have such a rule |
| Time of day | Every day at that time |
| Every so often | Every 5 to 480 minutes, counted from when you last woke or unlocked your Mac, or came back to it. Good for [breaks](#breaks) |
| Signal or Shortcuts | Anything that can run a command, Apple's Shortcuts too |

Glow asks for no permission for any of this. It learns that a camera or a network is in use, not what is in it, and it listens only for
what your rules need. Rules stay quiet when the rest of Glow does: while the Mac is locked, in full screen, or paused.

## Breaks

**Every so often** has a switch, **Start again after I've been away**. With it on, five minutes without a key, a click or a movement count as
a break, and the minutes start from zero when you come back. If you're away at the moment it's due, nothing plays. New rules have it on.
Rules you made with Glow 0.1.0 count as they did until you switch it on: click **⋯ › Edit**.

- **Watching isn't being away.** While an app keeps the display awake, as players, browsers and video calls do, you count as being there,
  even if you don't touch anything. Tools that only keep a Mac awake don't count: `caffeinate`, and apps with no Dock icon. An app that has
  a Dock icon and never lets the display sleep looks the same as a film to Glow, so with one of those open you're never away.
- **Reading is.** Five minutes on one page without scrolling look the same as an empty chair.
- **Put it off:** for five minutes after the effect has played, the menu bar menu offers to remind you again in five minutes. That works with
  the switch off too. The next interval is counted from the second reminder, and only one reminder can be put off at a time.

macOS doesn't say when someone leaves or comes back. So while such a rule is on, Glow asks how long ago the Mac was last touched: every five
minutes while you work, every minute while you're away or watching something, and once an interval while the screen is locked or dark. One
look takes less than a thousandth of a second of the processor. It learns how long ago, not which key or where, and needs no permission for
it. Coming back is noticed to within about a minute.

## Signals

Make a rule with a signal, say `build-done`, and send it from anywhere:

```sh
/Applications/Glow.app/Contents/MacOS/Glow --signal build-done
```

At the end of something slow:

```sh
make; /Applications/Glow.app/Contents/MacOS/Glow --signal build-done
```

## Triggers of your own, with Shortcuts

Apple's Shortcuts app can send a signal too, so whatever can start a shortcut can start a light:

1. In Glow, make a rule with **Signal or Shortcuts**, give it a name such as `my-light`, and click **Copy the command** under it.
2. In Shortcuts, open **Settings › Advanced** and turn on **Allow Running Scripts**.
3. Make a shortcut with the action **Run Shell Script** and paste the command.
4. Run it from the menu bar, a keyboard shortcut or Siri. On macOS 26 and later the **Automation** tab can also run it by itself, for
   example at a certain time or when something in a folder changes.

Glow still gets no permission from this: Shortcuts does the watching, and Glow only hears the name of the signal.

## Claude Code

When **Claude Code** finishes or needs an answer: add *Claude Code is done* from the ideas, click **Hook for Claude Code** under it in the list,
and paste that into `~/.claude/settings.json`. If you have hooks there already, add these next to them:

```json
{
  "hooks": {
    "Stop": [
      { "hooks": [{ "type": "command", "command": "/Applications/Glow.app/Contents/MacOS/Glow --signal claude-done || true" }] }
    ],
    "Notification": [
      { "hooks": [{ "type": "command", "command": "/Applications/Glow.app/Contents/MacOS/Glow --signal claude-done || true" }] }
    ]
  }
}
```

It prints nothing when it works. If no rule waits for the signal, or Glow isn't open, it says so and ends with 1.

If something else is on screen, a rule waits up to three seconds for its turn, and the same rule rests for five seconds after it plays. The
ones that answer you at once, shortcuts, an app's window and the app in front, don't wait, and rest for one second.

A shortcut that another app also has registered with macOS, such as a launcher's ⌥Space, keeps working there. One that nobody else has is
kept by Glow, so the app in front no longer gets those keys. Glow asks macOS for that shortcut only and never sees what you type.

An AI can make rules too: see [Glow and AI](ai.md).
