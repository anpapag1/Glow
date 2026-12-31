# Rules

A rule plays an effect when something happens. Make one in **Settings › Rules › New rule**, then press its sliders button to choose the
effect and the colours.

| When | |
|---|---|
| App | One app opens or closes, one that lives in the menu bar too |
| One device | A certain USB device or Bluetooth headphones, connected or disconnected. It takes the place of the usual effect for that device |
| Camera, Microphone | An app starts or stops using one |
| Wi‑Fi, VPN | It connects or drops |
| Time of day | Every day at that time |
| Every so often | Every 5 to 480 minutes, counted from when you last woke or unlocked your Mac. Good for breaks |
| Signal from outside | Anything that can run a command |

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

In **Shortcuts**, use *Run Shell Script* with the same line.

When **Claude Code** finishes answering, in `~/.claude/settings.json`:

```json
{
  "hooks": {
    "Stop": [
      { "hooks": [{ "type": "command", "command": "/Applications/Glow.app/Contents/MacOS/Glow --signal claude-done || true" }] }
    ]
  }
}
```

It prints nothing when it works. If no rule waits for the signal, or Glow isn't open, it says so and ends with 1.

If something else is on screen, a rule waits up to three seconds for its turn. The same rule rests for five seconds after it plays.

An AI can make rules too: see [Glow and AI](ai.md).
