# Glow and AI

An AI can design effects for Glow, add them, and change your settings. There are two ways to set it up, both in
**Settings › AI**.

## Copy a prompt

Write what you'd like, press **Copy prompt** and paste it to your AI. The prompt has the whole guide in it, so nothing needs to be
connected first.

- An AI that can run commands on your Mac, such as Claude Code, makes the effect, looks at pictures of it, adds it to Glow and gives it
  to the card you asked for.
- One that can't, such as a chat in a browser, writes the two files for you to paste into a **New effect**.

## Connect it by MCP

With [MCP](https://modelcontextprotocol.io) the tools are always there. **Stay connected** copies what you need, or type it yourself.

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

It runs only on your Mac. The AI's app starts it and talks to it directly; Glow opens no port and sends none of it online. The only
thing Glow ever asks the internet is [whether there is a new version](../README.md#new-versions), and that is off until you turn it on;
a connected AI can turn it on too. What the AI's own app sends to its maker is up to that app.

## What it can do

| Tool | |
|---|---|
| `effect_guide` | How an effect is written |
| `list_effects`, `read_effect` | What there is, and how it's made |
| `check_effect` | Tries an effect and gives back a picture of six moments of it. Nothing is added or shown on the screen |
| `save_effect` | Adds it. One with the same id is only replaced when asked, and the old one goes to the Bin |
| `customise` | What a card plays, in all its [states](tabs.md#states) or in one, and its colours, strength, speed and controls |
| `get_settings`, `change_settings` | Everything on the settings pages except Open at login, and [which screen](displays.md) plays |
| `rule_options`, `set_rule`, `read_rule`, `remove_rule` | [Rules](rules.md): play an effect when something else happens, also [written as text](advanced-rules.md) |
| `set_tab`, `place_card` | The [tabs](tabs.md) of the settings, and what is in each |
| `script_guide`, `save_script`, `read_script` | [Scripts](scripts.md) for what no rule can wait for. One runs only after you read it and allow it |
| `send_signal`, `clear_signal` | Sets off the rules that wait for a signal, and ends the ones that play until they are answered |
| `play` | Plays an effect once on your screen, unless Glow is [staying quiet](quiet.md) |

What an AI writes goes through the same checks as any other effect: see [Making an effect](making-effects.md). It can't delete effects,
and a rule can only pick from Glow's own list of things to wait for. It can write a [script](scripts.md), which doesn't run until you
have read it in Glow's settings and pressed **Allow**; no tool presses that for you.

From a shell, `Glow --tool <name>` runs one tool. It takes the arguments as JSON on standard input and says where it left a picture.
