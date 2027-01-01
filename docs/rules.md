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
| Keyboard language | The keyboard changes to another language: any, or the one you choose. [More](#keyboard-language) |
| Free space | The startup disk has less than 5 to 1000 GB available. [More](#free-space) |
| Time of day | Every day at that time |
| Every so often | Every 5 to 480 minutes, counted from when you last woke or unlocked your Mac, came back to it, or ended a pause. Good for [breaks](#breaks) |
| Signal or Shortcuts | Anything that can run a command, Apple's Shortcuts too |

Glow asks for no permission for any of this. It learns that a camera or a network is in use, not what is in it, and it listens only for
what your rules need. Rules stay quiet when the rest of Glow does: while the Mac is locked, in full screen, or paused. In a call or in the
quiet hours, if you turned those on, [some still play and some wait](quiet.md).

## Keyboard language

If you write in two alphabets, you know the half sentence in the wrong one. Under **Ideas**, **A colour for each language** makes a rule
for every language you have turned on, each in a colour of its own, with a soft glow at the notch that is over in a second. Or make one
rule for any language, if it's enough to know that it changed. A language with a rule of its own never gets the light for any.

- **It doesn't matter who changed it.** With *Automatically switch to a document's input source* on, macOS changes the language as you go
  from one app to another. That plays too, because it's when people are caught out.
- **Password fields don't count.** macOS turns them to Latin letters by itself and gives you your language back afterwards, and neither
  plays. If you switch with the keyboard while a password is being asked for, as with `sudo` in the Terminal, it does. Choosing from the
  menu bar there doesn't, because Glow can't tell that from a click in the field.
- **The last one wins.** Switch back and forth quickly and the new light takes the place of the old one. If something else is on screen,
  it waits up to three seconds, and plays only if that language is still in use.
- What is on when Glow opens isn't a change, and neither is what the lock screen does to the keyboard.
- A language you turn off in System Settings keeps its rule, which plays again if you turn it back on.
- With Reduce Motion on, every language gets the same soft glow, so the colours can't tell them apart.

"Language" here is what macOS calls an input source, so two layouts of English count as two. macOS sends news of each change; Glow
learns which one is on, never what you type.

## Free space

macOS has a warning for a full disk, at a limit of its own. Here you choose the limit, and the form shows how much you have now.

- It counts as the Finder does: what macOS would clear by itself when you need the room is available too.
- It plays once. For another light, the space has to rise a tenth above your limit, and at least 2 GB, and then fall again.
- If it can't be seen, because of full screen, a call, the quiet hours or a locked Mac, it comes later, as long as the disk is still that
  full. If the disk is already under the limit when you make the rule, it plays within a few minutes.
- With several limits passed at once, only the lowest plays.

macOS sends no news when free space changes, so while such a rule is on, Glow asks every five or six minutes. Each time takes a few
thousandths of a second.

## Breaks

**Every so often** has a switch, **Start again after I've been away**. With it on, five minutes without a key, a click or a movement count as
a break, and the minutes start from zero when you come back. If you're away at the moment it's due, nothing plays. New rules have it on.
Rules you made with Glow 0.1.0 count as they did until you switch it on: click **⋯ › Edit**.

- **Watching isn't being away.** While an app keeps the display awake, as players, browsers and video calls do, you count as being there,
  even if you don't touch anything. Tools that only keep a Mac awake don't count: `caffeinate`, and apps with no Dock icon. An app that has
  a Dock icon and never lets the display sleep looks the same as a film to Glow, so with one of those open you're never away.
- **Reading is.** Five minutes on one page without scrolling look the same as an empty chair.
- **A break of the [focus rounds](timer.md#focus-rounds) is a break.** Nothing plays during it, and every such rule counts from its end.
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

For something slow there is also [a line that fills as it gets on](progress.md), which needs no rule.

### Until you answer

A signal is over in two seconds, and something that waits for you may need longer than that. Turn on **Until I answer** in the rule, and
its effect plays again every 30 seconds until the same name comes with `--clear`, or until ten minutes have passed:

```sh
/Applications/Glow.app/Contents/MacOS/Glow --clear build-done
```

Nothing is on the screen between two times. Locking the Mac, pausing Glow, or turning the rule off ends it too, and so does **Stop
reminding me** in the menu bar. In full screen it stays quiet and goes on afterwards, if the ten minutes aren't over. A signal that comes
while the Mac is locked or Glow is paused is lost, like any other.

### A colour for each project

`--project` says what a signal is about. Give it a folder or any other name:

```sh
/Applications/Glow.app/Contents/MacOS/Glow --signal build-done --project "$PWD"
```

With **A colour for each project** turned on in the rule, the light takes a colour worked out from that name, the same one every time.
It's off at first, and then the rule's own colours are used. There are 360 hues, so now and then two projects look alike.

Each project waits for its own answer: `--clear` with a `--project` ends that one only, and without it all of them. Two that wait together
take turns, at least ten seconds apart.

What a signal carries can be read by any program on your Mac. That is its name and the number of the hue; the folder itself is never sent.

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
says so. While the Mac is locked, something is in full screen, or Glow is [quiet for a call or the night](quiet.md), nothing plays and the
shortcut carries on; the action's result says that Glow stayed quiet.

Glow still gets no permission from this: Shortcuts does the watching, and Glow only hears what to play. If you build Glow yourself, the
actions need Xcode. The command line tools alone make the same app without them.

### With a command instead

For a script, or a Glow without the actions, the [command](#signals) does what **Send a signal** does. Glow has to be open. In Shortcuts
it goes in **Run Shell Script**, after you turn on **Allow Running Scripts** in **Settings › Advanced**.

## Claude Code

There are two ideas for it, with a light each: **Claude Code is done**, and **Claude Code needs you**, which plays again until you
answer. Add the ones you want, click **Hook for Claude Code** under either in the list, and paste that into
`~/.claude/settings.json`. If you have hooks there already, add these next to them:

```json
{
  "hooks": {
    "Stop": [{ "hooks": [{ "type": "command", "command": "/Applications/Glow.app/Contents/MacOS/Glow --signal claude-done --clear claude-waiting --project \"$CLAUDE_PROJECT_DIR\" || true", "timeout": 5 }] }],
    "Notification": [{ "matcher": "permission_prompt|elicitation_dialog|elicitation_url_dialog|agent_needs_input", "hooks": [{ "type": "command", "command": "/Applications/Glow.app/Contents/MacOS/Glow --signal claude-waiting --project \"$CLAUDE_PROJECT_DIR\" || true", "async": true }] }],
    "UserPromptSubmit": [{ "hooks": [{ "type": "command", "command": "/Applications/Glow.app/Contents/MacOS/Glow --clear claude-waiting --project \"$CLAUDE_PROJECT_DIR\" || true", "async": true }] }],
    "PostToolBatch": [{ "hooks": [{ "type": "command", "command": "/Applications/Glow.app/Contents/MacOS/Glow --clear claude-waiting --project \"$CLAUDE_PROJECT_DIR\" || true", "async": true }] }],
    "Interrupt": [{ "hooks": [{ "type": "command", "command": "/Applications/Glow.app/Contents/MacOS/Glow --clear claude-waiting --project \"$CLAUDE_PROJECT_DIR\" || true", "timeout": 5 }] }],
    "SessionEnd": [{ "hooks": [{ "type": "command", "command": "/Applications/Glow.app/Contents/MacOS/Glow --clear claude-waiting --project \"$CLAUDE_PROJECT_DIR\" || true", "timeout": 5 }] }]
  }
}
```

- It needs a Glow that has **Claude Code needs you** among its ideas. In older ones `--clear` doesn't exist.
- A hook you copied before, which sends `claude-done` both times, goes on working as it did. To get the second light, replace it.
- `Notification` comes once a question has waited for about six seconds and you haven't typed, so there is no light while you're
  there to answer.
- The light is cleared when the tools Claude asked for have run, or when you write something, press Esc or leave. Claude Code says
  nothing at the moment you press Yes, so if you allow something that takes long, the light may come back until it ends. **Stop
  reminding me** in the menu bar ends it sooner.
- Two sessions in the same folder, or a subagent at work in the background, count as one project: what one does clears the light
  of the other. Worktrees are folders of their own.
- `Interrupt` needs Claude Code 2.1.335. An older one warns that it doesn't know it and skips it; leave that line out there.

## Codex CLI

Codex has [hooks](https://learn.chatgpt.com/docs/hooks) of the same kind. These go in `~/.codex/hooks.json`, and send the same two
signals, so the same two rules play. Codex runs a new hook only after you have looked at it: open `/hooks` and trust them.

```json
{
  "hooks": {
    "Stop": [{ "hooks": [{ "type": "command", "command": "/Applications/Glow.app/Contents/MacOS/Glow --signal claude-done --clear claude-waiting --project \"$PWD\" || true", "timeout": 5 }] }],
    "PermissionRequest": [{ "hooks": [{ "type": "command", "command": "/Applications/Glow.app/Contents/MacOS/Glow --signal claude-waiting --project \"$PWD\" || true", "async": true }] }],
    "UserPromptSubmit": [{ "hooks": [{ "type": "command", "command": "/Applications/Glow.app/Contents/MacOS/Glow --clear claude-waiting --project \"$PWD\" || true", "async": true }] }],
    "PostToolUse": [{ "hooks": [{ "type": "command", "command": "/Applications/Glow.app/Contents/MacOS/Glow --clear claude-waiting --project \"$PWD\" || true", "async": true }] }],
    "Interrupt": [{ "hooks": [{ "type": "command", "command": "/Applications/Glow.app/Contents/MacOS/Glow --clear claude-waiting --project \"$PWD\" || true", "timeout": 3 }] }],
    "SessionEnd": [{ "hooks": [{ "type": "command", "command": "/Applications/Glow.app/Contents/MacOS/Glow --clear claude-waiting --project \"$PWD\" || true", "timeout": 3 }] }]
  }
}
```

Codex sends `PermissionRequest` as soon as it asks, so here the light comes at once, even while you're looking at the question.

## Gemini CLI

Since June 2026 [Gemini CLI](https://geminicli.com/docs/hooks/) is only for people with a paid API key or a company licence. Its
hooks go in `~/.gemini/settings.json`. It waits for each hook and wants JSON back, which is why Glow runs in the background here
and the hook answers `{}`.

```json
{
  "hooks": {
    "AfterAgent": [{ "hooks": [{ "type": "command", "command": "/Applications/Glow.app/Contents/MacOS/Glow --signal claude-done --clear claude-waiting --project \"$GEMINI_PROJECT_DIR\" >/dev/null 2>&1 & echo '{}'" }] }],
    "Notification": [{ "matcher": "ToolPermission", "hooks": [{ "type": "command", "command": "/Applications/Glow.app/Contents/MacOS/Glow --signal claude-waiting --project \"$GEMINI_PROJECT_DIR\" >/dev/null 2>&1 & echo '{}'" }] }],
    "BeforeAgent": [{ "hooks": [{ "type": "command", "command": "/Applications/Glow.app/Contents/MacOS/Glow --clear claude-waiting --project \"$GEMINI_PROJECT_DIR\" >/dev/null 2>&1 & echo '{}'" }] }],
    "AfterTool": [{ "hooks": [{ "type": "command", "command": "/Applications/Glow.app/Contents/MacOS/Glow --clear claude-waiting --project \"$GEMINI_PROJECT_DIR\" >/dev/null 2>&1 & echo '{}'" }] }],
    "SessionEnd": [{ "hooks": [{ "type": "command", "command": "/Applications/Glow.app/Contents/MacOS/Glow --clear claude-waiting --project \"$GEMINI_PROJECT_DIR\" >/dev/null 2>&1 & echo '{}'" }] }]
  }
}
```

For any of these, a light of its own takes a rule of its own: change the name of the signal in the hook, and make a rule that
waits for it.

## When a signal doesn't play

`--signal` prints nothing when it works. If no rule waits for the signal, or Glow isn't open, it says so and ends with 1.
`--clear` is fine with there being nothing to clear. In the hooks, `|| true` keeps any of that from bothering the agent.



If something else is on screen, a rule waits up to three seconds for its turn, and the same rule rests for five seconds after it plays; one
for a device or a language doesn't rest. The
ones that answer you at once, shortcuts, an app's window and the app in front, don't wait, and rest for one second.

A shortcut that another app also has registered with macOS, such as a launcher's ⌥Space, keeps working there. One that nobody else has is
kept by Glow, so the app in front no longer gets those keys. Glow asks macOS for that shortcut only and never sees what you type.

An AI can make rules too: see [Glow and AI](ai.md).
