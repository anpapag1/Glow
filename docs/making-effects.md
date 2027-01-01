# Making an effect for Glow

An effect is a folder whose name ends in `.gloweffect`, with two files in it:

```
My effect.gloweffect
├── effect.json     what it's called, how long it lasts, what can be changed
└── effect.metal    one function that says what colour each point of the screen is
```

The quickest start is **Settings › Effects › New effect**. Glow makes a small one that already works and shows it in the Finder.
Open `effect.metal` in any text editor, change something and save: the preview in Settings follows. If there's a mistake, the same page
tells you the line.

You can also have an AI make it: see [Glow and AI](https://github.com/anpapag1/Glow/blob/main/docs/ai.md).

## The function

```metal
float4 effect(float2 p, Glow glow, Controls my) {
  float up = glow.size.y - p.y;                       // how far from the bottom edge
  float light = kit::line(up, my.width);              // bright at the edge, fading upwards
  light *= kit::fade(glow, 0.15, 0.6);                // in over 0.15 s, out over 0.6 s
  return float4(my.hue * light, 0);
}
```

It runs for every point of the screen, on every frame. `p` is the point, in points from the top left corner. Give back red, green, blue
and, for wake effects, how much of the black cover is left. Black is no light at all, and a dark colour lets what is behind it through:
see [Things that aren't light](#things-that-arent-light) for a brown that stays brown.

It's the [Metal Shading Language](https://developer.apple.com/metal/Metal-Shading-Language-Specification.pdf), so `sin`, `mix`,
`smoothstep` and the rest are there.

**`glow`, the moment**

| | |
|---|---|
| `size` | the screen, in points |
| `notch`, `notchSize` | the middle of the notch and its size (without a notch, a place of 185 by 24 at the top middle) |
| `time`, `duration` | seconds since it began, and how long it lasts |
| `progress` | the same, from 0 to 1 |
| `side` | where the cable is: 0 left, 1 right, 2 when Glow can't tell |
| `leaving` | true when something was pulled out |
| `hasNotch` | false on a screen without a notch. Nothing hides what you draw there then, so leave the shape out and start from the edge |

**`kit`, a few helpers**

| | |
|---|---|
| `kit::line(d, width)` | a soft line of light, `d` points away |
| `kit::fade(glow, in, out)` | 0 to 1 at the start and back to 0 at the end, in seconds |
| `kit::along(p, glow)` | 0 by the cable, 1 at the far end |
| `kit::box(p, half, radius)` | distance to a rounded box round (0, 0) |
| `kit::random(x)`, `kit::noise(x)` | the same number for the same `x`; noise is the smooth one. Both take a `float` or a `float2` |

## effect.json

```json
{
  "format": 1,
  "id": "yourname.my-effect",
  "name": "My effect",
  "author": "You",
  "about": "One line about it",
  "kind": "edge",
  "edges": ["bottom"],
  "duration": 1.8,
  "leaving": 0.9,
  "controls": [
    { "id": "hue", "name": "Colour", "color": "#5A7BFF" },
    { "id": "width", "name": "Thickness", "min": 4, "max": 40, "value": 14 }
  ]
}
```

| | |
|---|---|
| `format` | always 1 |
| `id` | yours alone: small letters, digits, dots and dashes |
| `name` | up to 40 characters |
| `kind` | `edge` for connections and battery, `wake` for waking up |
| `duration` | seconds: 0.4 to 5, or up to 3 for `wake` |
| `leaving` | optional, `edge` only: 0.3 to 3 seconds. Plays with `glow.leaving` true when something is pulled out. Without it, the card keeps its own goodbye |
| `edges` | optional: any of `top`, `bottom`, `left`, `right`. The bottom if you leave it out |
| `depth` | optional: how far from the edge it may draw, 40 to 240 points. 112 if you leave it out |
| `solid` | optional, `edge` only: `true` when it draws things and not only light |
| `controls` | optional, up to 8. Each becomes `my.<id>`: a colour (`float3`) or a slider (`float`) |
| `color`, `poster` | optional: its colour in Settings, and the second shown while the preview is still |
| `author`, `about` | optional |

## Things that aren't light

Light is see-through, and the darker it is the more so. To draw a thing, like a leaf or a coffee bean, put `"solid": true` in
`effect.json`. The fourth number you give back is then how much of the desktop that point hides: 1 for the thing, 0 for the light round
it, and in between for a soft edge, with the colour multiplied by it.

```metal
  float leaf = smoothstep(1.0, -1.0, distance_to_it);
  return float4(mix(glow_round_it, my.hue, leaf), leaf);
```

What is solid keeps its colour: Strength changes only the light. It may hide up to a third of the screen, and only near the edges.
Before 0.2.1 Glow draws the same effect as light.

## Wake effects

The screen starts black. The fourth number you give back is how much of that black is left at `p`: 1 hides the desktop, 0 shows it.
[Curtain](../effects/Curtain.gloweffect) is a short one to read.

## What Glow does for you, and what it won't accept

- The light fades out over the last quarter of a second, and near the end of its strip, whatever the effect does.
- An `edge` effect can't cover the desktop, unless it says it's `solid`; then only near the edges.
- Strength is evened out, so that yours is about as bright as the others. People can still turn it up, slow it down or paint it in their
  own colours.
- With Reduce Motion on, people get Glow's soft glow instead.

Before accepting an effect Glow draws it where nobody sees it. It says no when:

- a frame takes more than 12 ms, with the sliders where you put them or all the way to either end;
- a part of the screen, or one colour in it, goes up and down more than 3 times a second when played at one and a half times its speed,
  because flashing can hurt people. Added effects never play faster than that;
- nothing shows;
- it's `solid` and hides more than a third of the screen;
- it has `#include`, `#import`, `#pragma`, `[[attributes]]` or `device`. `#define` and `#if` are fine;
- outside comments it has anything but plain ASCII, a raw string (`R"…"`) or a `'` inside a number, which could hide an `#include`. Text in
  quotes can't have `/`, `\`, `'` or `@` in it either. A mistake in lines joined with `\` is reported at the first of them.

The flashing is looked for on a MacBook's screen with the cable on either side, and on a display without a notch. This finds mistakes; someone who sets
out to hide flashing from it could, so add effects from people you trust.

If one still holds up the graphics card while it plays, Glow stops it. After the third time it stays off, until its files change or you
choose Try again.

An effect gets the time, the size of the screen and its controls, and gives back a colour. It isn't given any files, the
network or what's on the screen.

## Sharing

Zip the folder and send it. To add one, people drop the folder on **Settings › Effects** or double-click it.

If you'd like yours to come with Glow, open a pull request that adds it to [`effects/`](../effects), under a licence that allows it. The
tests check it like the rest: `./test.sh`.
