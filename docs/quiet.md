# When Glow stays quiet

Glow plays nothing while the Mac is locked, except the charging light, or while it's paused from the menu bar. In full screen it's quiet
too, unless you turn that off in **Settings › Quiet**. Two more switches are there, both off at first:

- **Quiet during calls:** while any app is using the camera or the microphone.
- **Quiet hours:** every day between two times, past midnight too. They follow the clock on your Mac, so they move with you to
  another time zone.

While one of them holds Glow back, the menu bar menu says so: *Quiet during a call*, or *Quiet until 07:00*.

| | In a call | In the quiet hours |
|---|---|---|
| Waking up | plays | plays |
| A click on a picture in the settings, a rule with a keyboard shortcut | plays | plays |
| A rule about the camera or the microphone | plays | plays |
| [The timer](timer.md), its line and its effects, also in focus rounds | plays | plays |
| The line of [a job's progress](progress.md) | stays | stays |
| The effect at a job's end | waits until after the call, for up to 10 minutes | doesn't |
| Battery low and very low | plays | doesn't; macOS still warns you itself |
| [A mouse or keyboard running low](battery.md#mouse-and-keyboard) | waits; Glow looks again every 15 minutes | waits until they're over |
| Battery full | waits until the battery's next change after the call | doesn't |
| A rule with a time, every so often, or a signal | the latest one plays after the call | doesn't |
| [A rule about free space](rules.md#free-space) | waits; Glow looks again every five minutes | waits until they're over |
| Cables, the charger, headphones, displays and every other rule | doesn't | doesn't |

Of the rules that waited for a call to end, only the latest plays, about five seconds after it, and only if it came in the last 15
minutes. Nothing from the quiet hours plays later. When both hold, the quiet hours decide. A signal that is cleared during the call
doesn't play. One that plays until you answer goes on waiting, and comes within half a minute of the end of the call, for up to ten
minutes after it was sent.

## What Glow can and can't tell

Glow asks for no permission for this. macOS tells it that some app is using a camera or a microphone, and that is what it takes for a call. So:

- **Some apps keep the microphone open all the time**: some tools for dictation, voice control, recording or removing noise. With one of those
  running, Quiet during calls keeps Glow quiet all day. If the menu says *Quiet during a call* and you aren't in one, Control Center shows
  which app it is. Close it, or leave the switch off.
- **It can't tell when your screen is being shared.** If you share it with both the camera and the microphone off, or only listen in, effects
  play as usual. Pause Glow from the menu bar first.
- Recording a voice memo counts as a call too.

It listens to the camera and the microphone only while this switch or one of your [rules](rules.md) needs it, and never looks at the clock
in between: it checks at the moment something would play.
