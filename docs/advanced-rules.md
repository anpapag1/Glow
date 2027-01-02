# Rules written as text

The form under **New rule** covers one thing that happens. For conditions, several triggers in one rule, something that has to last, or
states of your own, press **Advanced…** in **Settings › Rules**, or in **Add** in any tab. It opens an editor with an example:

```
{
  "name": "Build",
  "only_if": { "time": "09:00-18:00", "not_in_front": "FaceTime" },
  "states": {
    "running": { "when": { "signal": "build-start" } },
    "done":    { "when": { "signal": "build-ok" } },
    "failed":  { "when": { "signal": "build-failed" }, "repeat": true }
  }
}
```

Mistakes show as you type, each with its line, and nothing is saved until they are gone. Below the text, every state is there in words with a
button that plays it. To change a rule later: **⋯ › When it plays**.

The text only describes: it holds no commands. For what Glow can't see by itself, your own program sends a
[signal](rules.md#signals), with the commands to copy under the rule in the list, or a [script](scripts.md) that you have allowed
tells Glow.

## The states

From 1 to 8, each under a name you choose. Their order gives them their numbers. Each has:

| | |
|---|---|
| `when` | What brings it in. Several, where any will do, go in a list: `[ { … }, { … } ]` |
| `out` | `true`: it has a way out, when what brought it in ends. Or something else that takes it out: `{ "signal": "…" }` |
| `repeat` | `true`, for signals, scripts and `plays`: again every 30 seconds, for up to ten minutes, until the signal is [cleared](rules.md#signals), the script writes `off` or the sound stops |
| `only_if` | Conditions for this state only |

## What it can wait for

The same things as [any rule](rules.md), one in each `{ }`:

- `"signal": "build-ok"`
- `"script": "backup-drive"`, a [script](scripts.md) by its id or its name
- `"app"`, `"window"`, `"front"`, `"plays"` (it plays sound) or `"awake"` (it keeps the Mac awake), with an app's name or its bundle id
- `"device": "My disk"`, which has to be connected when you first write it
- `"shortcut": "option+k"`, `"time": "18:00"`, `"every": 50` in minutes
- `"sound": "AirPods"`, or `true` for any output
- `"camera"`, `"microphone"`, `"internet"`, `"wifi"`, `"vpn"`, `"lowpower"`, `"heat"` or `"capslock"`, with `true`

Two more can go beside it, for things that have an end:

- `"ends": true`: when it stops, closes or drops, not when it starts
- `"for_minutes": 30`: only once it has gone on for that long, from 1 to 1440 minutes. Time asleep doesn't count. What was already on when
  Glow started isn't counted either, and neither is a device

```
"when": { "camera": true, "for_minutes": 30 }
```

## Conditions

In `only_if`, for the whole rule or for one state. All of them have to hold at the moment it would play; if they don't, nothing plays later.

| | |
|---|---|
| `time` | `"09:00-18:00"`, past midnight too |
| `days` | `"mon-fri"`, or a list: `["mon", "wed", "sat"]` |
| `power` | `"battery"` or `"charger"` |
| `in_front`, `not_in_front` | An app, or a list of them |

## Its light

The rule is a card like any other, in the tab you choose. The effect you give it plays in every state, each with the effect's own state of the
same number, so effects with fewer are greyed out. A single state can have [an effect of its own](tabs.md#states). A state keeps its light when
you give it another name.

An AI that is [connected](ai.md) writes and reads the same text, and gets the same mistakes back.
