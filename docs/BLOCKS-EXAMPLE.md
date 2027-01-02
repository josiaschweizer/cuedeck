# Blocks as JSON – example

As of 2026-12-19. Since phase 4 blocks, timers and sources are edited in the app (palette, inspector, settings). They are stored as JSON in the file, and loading them from a JSON file still works, e.g. for positions measured in Figma. There are two ways to get them into a project from a file.

## Option 1 (recommended): "Bausteine aus JSON laden …"

1. Copy and adapt [`blocks-example.json`](blocks-example.json).
2. Open the project in Cuedeck, choose **Präsentation › Bausteine aus JSON laden …** and pick the file.
3. The status bar shows "6 Bausteine aus … übernommen". The blocks are visible on the slides right away; ⌘S saves.

Rules when loading:

- Slides are addressed by their **number in the slide list** (`"2"`, `"32"`), not by id.
- The blocks of a listed slide are **replaced**; other slides stay unchanged.
- `timerGroups`, `timers` and `sources` are replaced if present in the file; if missing, the old ones stay.
- `resetResultsKey` (optional) sets a key for "reset results".
- Errors (invalid JSON, slide does not exist) appear in red in the status bar; the project then stays unchanged.

## Option 2: edit the files inside the .cuedeck archive

A `.cuedeck` file is a ZIP (see [FILE-FORMAT.md](FILE-FORMAT.md)). Close the project in Cuedeck first.

```sh
mkdir /tmp/deck && cd /tmp/deck
unzip ~/Desktop/VA.cuedeck
open -e presentation.json           # slide order, timers, groups, sources
open -e slides/<id>.json            # one slide with its blocks
zip -X -r ~/Desktop/VA-new.cuedeck .
```

Blocks are in the `blocks` of a slide's file; the order of the slides is in `slides` in `presentation.json`.

## Example: race on slide 02, recap on slide 32

Contents of [`blocks-example.json`]:

```json
{
  "slides": {
    "2": [
      { "id": "s02-phoneA", "type": "screen", "x": 18.0208, "y": 19.0741, "w": 18.125, "h": 69.2593,
        "properties": { "source": "phoneA", "fill": "fill", "radius": 54, "island": true } },
      { "id": "s02-phoneB", "type": "screen", "x": 63.8542, "y": 19.0741, "w": 18.125, "h": 69.2593,
        "properties": { "source": "phoneB", "fill": "fill", "radius": 54, "island": true } },
      { "id": "s02-timerA", "type": "timer", "x": 39.5833, "y": 41.8519, "w": 20.8333, "h": 7.7778,
        "properties": { "timer": "googleMaps",
          "style": { "font": "Geist Mono", "weight": "medium", "size": 72, "letterSpacing": -2,
                     "color": "#F3F6EC", "align": "center" } } },
      { "id": "s02-timerB", "type": "timer", "x": 39.5833, "y": 50.3704, "w": 20.8333, "h": 7.7778,
        "properties": { "timer": "findMySpot",
          "style": { "font": "Geist Mono", "weight": "medium", "size": 72, "letterSpacing": -2,
                     "color": "#C7ED16", "align": "center" } } }
    ],
    "32": [
      { "id": "s32-resultA", "type": "timerResult", "x": 5.4167, "y": 35.1852, "w": 40.625, "h": 31.2963,
        "properties": { "timer": "googleMaps", "placeholder": "?:??",
          "style": { "font": "Geist Mono", "weight": "light", "size": 260, "letterSpacing": -3,
                     "color": "#F3F6EC", "align": "left" } } },
      { "id": "s32-resultB", "type": "timerResult", "x": 51.25, "y": 35.1852, "w": 40.625, "h": 31.2963,
        "properties": { "timer": "findMySpot", "placeholder": "?:??",
          "style": { "font": "Geist Mono", "weight": "light", "size": 260, "letterSpacing": -3,
                     "color": "#C7ED16", "align": "left" } } }
    ]
  },
  "timerGroups": {
    "race": { "label": "Rennen", "startKey": "g", "resetKey": "r" }
  },
  "timers": {
    "googleMaps": { "label": "Google Maps", "group": "race", "mode": "stopwatch", "stopKey": "1" },
    "findMySpot": { "label": "FindMySpot", "group": "race", "mode": "stopwatch", "stopKey": "2" }
  },
  "sources": {
    "phoneA": { "label": "iPhone Google Maps", "switchKey": "a",
                "sources": [ { "type": "usb" }, { "type": "window", "match": "AirPlay" } ] },
    "phoneB": { "label": "iPhone FindMySpot", "switchKey": "d",
                "sources": [ { "type": "usb" } ] }
  }
}
```

Slides 2 and 32 match the Figma deck exactly (measured on the 1920 × 1080 canvas, converted to percent). Slide 2: each screen block covers the "Screen Platzhalter" rectangle (346/1226, 206, 348 × 748, radius 54) with the Dynamic Island on top; the two timers are stacked in the gap of the center divider (x 760, w 400, y 452 and 544, h 84), above the "Zeit" label from the SVG, colored like the titles above the phones. Slide 32: the results sit where the hidden "Zeit Google Maps" / "Zeit FindMySpot" texts are (x 104/984, y 380, 260 px Geist Mono Light, −3 %), widened to 780 px so longer times like "12:34" fit.

## Fields

**All blocks:** `id` (free, unique), `type`, `x`, `y`, `w`, `h` as percentages of the slide (1920 × 1080). `x`/`y` is the top-left corner. The fields in the table below are in `properties`. The older form with these fields directly in the block still loads.

The other types (`text`, `shape`, `line`, `image`) are described in [FILE-FORMAT.md](FILE-FORMAT.md), the interface behind all of them in [BLOCKS.md](BLOCKS.md).

| Type | Fields | Display |
| --- | --- | --- |
| `timer` | `timer` (id from `timers`), `style` | Stopwatch m:ss, 0:00 until started |
| `timerResult` | `timer`, `placeholder` (default `?:??`), `style` | Stopped time, the placeholder before that |
| `screen` | `source` (id from `sources`), `fill` (`fill` = fill the frame, `fit` = show everything), `radius` (corner radius in pixels of the 1920-wide slide), `island` (`true` draws a Dynamic Island capsule, 120 × 34 px, 20 px below the top edge), `background` (hex color behind the picture, default black) | Live picture; "nicht verbunden" without a signal |

**`style`** (all optional): `font` (font family, e.g. `Geist Mono`; if not installed, the system font is used, monospaced for mono families), `weight` (`thin`, `extralight`, `light`, `regular`, `medium`, `semibold`, `bold`, `extrabold`, `black`), `size` (font size in pixels of the 1920-wide slide; without it, sized to the block height), `letterSpacing` (percent of the font size, as in Figma, e.g. `-2`), `color` as hex (`#C7ED16`), `align` (`left`, `center`, `right`). Digits are always monospaced, so a running timer does not jitter.

All sizes (positions in percent, font sizes, radii and the island in slide pixels) scale with the stage, so the editor, projector and presenter previews look identical.

**Timers:** `label`, `group` (id from `timerGroups`), `mode` (only `stopwatch` today), `stopKey` (stops the timer; pressed again it resumes from the stopped time).
**Groups:** `label`, `startKey` (starts all timers of the group), `resetKey` (all back to 0:00).
**Source slots:** `label`, `sources` (first = main source, others = fallbacks), `switchKey` (to the next source).

Every key field (`startKey`, `resetKey`, `stopKey`, `switchKey`, `resetResultsKey`) takes one key as a string or several as an array, e.g. `"stopKey": ["2", "pagedown"]`.

Source `usb`:

- without further fields: a free iPhone that no other slot uses. Slots are served in alphabetical order of their id (`phoneA` before `phoneB`): the first plugged-in iPhone goes to the first slot, the next one to the next slot. With only one iPhone the second slot shows "nicht verbunden". A slot remembers its iPhone, so after unplugging and replugging it returns to the same slot.
- `"match": "Josias iPhone"`: the iPhone whose name contains this (recommended with two iPhones because the assignment is then unambiguous; the name as in Settings › General › About). Slots with `match` or `deviceId` go first; slots without them never take their device.
- `"deviceId": "…"`: exact device id

Source `window`: `"match"` is part of the window title or app name (default `AirPlay`). Requires the screen recording permission.

## Keys

Allowed are single characters (`"g"`, `"1"`) and names: `space`, `return`, `enter`, `tab`, `esc`, `left`, `right`, `up`, `down`, `pageup`, `pagedown`, `home`, `end`, `f1`–`f12`, `num0`–`num9` (keypad).

Project keys take precedence, but only while the action makes sense; otherwise the app-wide binding from the settings (⌘,) applies:

| Action | Only applies when … | Otherwise |
| --- | --- | --- |
| Stop timer (`stopKey`) | this timer is running | e.g. "1" = digit for number + ↩ |
| Resume timer (`stopKey` again) | this timer is stopped **and** the current slide shows it | digit, so "32" + ↩ on another slide does not restart the timer on "2" |
| Start group (`startKey`) | all timers of the group are at 0:00 | standard binding of the key |
| Reset group (`resetKey`) | at least one timer of the group is not at 0:00 | standard binding |
| Switch source (`switchKey`) | the slot has more than one source | standard binding |
| Reset results (`resetResultsKey`) | always (with confirmation) | – |

A resumed timer has no result until it is stopped again: result blocks show `?:??` meanwhile, and the new time is saved on the next stop. Other timers of the group are not affected.

That is why "1" and "2" can stop the timers during the race and type slide numbers as usual before and after. Do not bind `b` and `s` (projector, swap screens), arrows, space, Page Up/Down or Esc.
