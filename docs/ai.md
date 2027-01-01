# Glow and AI

An AI can design effects for Glow, add them, and change your settings. There are two ways to set it up, both in
**Settings › More effects**.

## Copy a prompt

Write what you'd like, press **Copy prompt** and paste it to your AI. The prompt has the whole guide in it, so nothing needs to be
connected first.

- An AI that can run commands on your Mac, such as Claude Code, makes the effect, looks at pictures of it, adds it to Glow and gives it
  to the card you asked for.
- One that can't, such as a chat in a browser, writes the two files for you to paste into a **New effect**.

## Connect it by MCP

With [MCP](https://modelcontextprotocol.io) the tools are always there. **Connect by MCP** copies what you need, or type it yourself.

For Claude Code:

```sh
claude mcp add --scope user glow -- /Applications/Glow.app/Contents/MacOS/Glow --mcp
```

For other apps that take JSON, such as Claude Desktop or Cursor:

```json
{
  "mcpServers": {
    "glow": { "command": "/Applications/Glow.app/Contents/MacOS/Glow", "args": ["--mcp"] }
  }
}
```

It runs only on your Mac. The AI's app starts it and talks to it directly; Glow opens no port and never goes online. What the AI's own
app sends to its maker is up to that app.

## What it can do

| Tool | |
|---|---|
| `effect_guide` | How an effect is written |
| `list_effects`, `read_effect` | What there is, and how it's made |
| `check_effect` | Tries an effect and gives back a picture of six moments of it. Nothing is added or shown on the screen |
| `save_effect` | Adds it. One with the same id is only replaced when asked, and the old one goes to the Bin |
| `customise` | What a card plays, and its colours, strength, speed and controls. `follow_palette` gives it the palette's colours or keeps them off |
| `get_settings`, `change_settings` | Everything on the settings pages except Open at login, with [which screen](displays.md) plays, the battery's levels and the [palette](palettes.md) |
| `rule_options`, `set_rule`, `remove_rule` | [Rules](rules.md): play an effect when something else happens. `rule_options` also says which devices, apps and keyboard languages there are, and how much space is free |
| `send_signal`, `clear_signal` | Sets off the rules that wait for a signal, and ends the ones that play until they are answered |
| `timer` | Starts, lengthens or stops [the timer](timer.md) or focus rounds, skips to their next part, or says how much is left |
| `progress` | Shows how far a long task is, as [a line that fills](progress.md) the bottom edge of your screen |
| `play` | Plays an effect once on your screen, unless Glow is [staying quiet](quiet.md) |

What an AI writes goes through the same checks as any other effect: see [Making an effect](making-effects.md). It can't delete effects,
and a rule can only pick from Glow's own list of things to wait for: it never runs anything.

From a shell, `Glow --tool <name>` runs one tool. It takes the arguments as JSON on standard input and says where it left a picture.
