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
| Caps Lock | It comes on or goes off. This is the one thing Glow has to keep checking, which takes about 0.1% of a processor core while you have such a rule |
| Time of day | Every day at that time |
| Every so often | Every 5 to 480 minutes, counted from when you last woke or unlocked your Mac. Good for breaks |
| Signal or Shortcuts | Anything that can run a command, Apple's Shortcuts too |

Glow asks for no permission for any of this. It learns that a camera or a network is in use, not what is in it, and it listens only for
what your rules need. Rules stay quiet when the rest of Glow does: while the Mac is locked, in full screen, or paused.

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

Glow has four actions in Apple's Shortcuts app, so whatever can start a shortcut can start a light:

| Action | |
|---|---|
| Play an effect | Any card, wake effect or rule, as you have set it |
| Send a signal | Sets off the rule that waits for it. Pick one from the list, or search for a new name to type it |
| Pause Glow | For an hour, until morning, or until you resume it |
| Resume Glow | Switches the effects back on |

1. In Shortcuts, make a shortcut, search for **Glow** and add one of them.
2. Run it from the menu bar, a keyboard shortcut, Spotlight or Siri. On macOS 26 and later the **Automation** tab can also run it by
   itself, for example at a certain time or when something in a folder changes.

To only play something, **Play an effect** is enough. With **Send a signal** the choice stays in Glow: make a rule with **Signal or
Shortcuts**, and change its effect or switch it off there without touching the shortcut.

If Glow isn't open, the action opens it in the menu bar. While Glow is paused, or when no rule waits for the signal, the shortcut stops and
says so. While the Mac is locked or something is in full screen nothing plays and the shortcut carries on; the action's result says that
Glow stayed quiet.

Glow still gets no permission from this: Shortcuts does the watching, and Glow only hears what to play. If you build Glow yourself, the
actions need Xcode. The command line tools alone make the same app without them.

### With a command instead

For a script, or a Glow without the actions, the [command](#signals) does what **Send a signal** does. Glow has to be open. In Shortcuts
it goes in **Run Shell Script**, after you turn on **Allow Running Scripts** in **Settings › Advanced**.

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
