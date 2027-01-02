# The .cuedeck file

A `.cuedeck` file is one ZIP archive. The Mac app (`Document/DeckPackage.swift`) and the web version
(`web/src/lib/deck-file.ts`) follow the same rules; a change in one has to be repeated in the other.

```text
Presentation.cuedeck
├── presentation.json         slide order, settings, colors and fonts, timers, groups, sources
├── results.json              timer results and their revision
├── slides/<id>.json          one file per slide
├── media/<sha256>.<ending>   pictures and videos, each stored once
└── damaged/…                 only after a repair: originals of files that could not be read
```

- JSON is written with sorted keys. Positions and sizes are percentages of the 1920 × 1080 slide, other lengths are
  pixels of that slide. Colors are `"#RRGGBB"` or `"#RRGGBBAA"`.
- PNG, JPEG and videos are stored without compression. Unchanged media are copied as they are when saving.
- Media that nothing refers to are left out when saving. A reference is any string that is exactly a media path, also
  in fields the app does not know.

## presentation.json

| Field | Meaning |
| --- | --- |
| `version` | Format version, `2`. Higher values are kept. |
| `projectId` | Identifies the presentation for results, backups and recovery after a crash |
| `slides` | Slide ids in order. The order is only here. |
| `settings` | `fadeMs`, `presentationScreen`, `resetResultsKey` |
| `theme` | Optional: `colors` and `fonts` by role, e.g. `{"colors": {"accent": "#C7ED16"}, "fonts": {"body": "Geist"}}`. Not used yet. |
| `timerGroups`, `timers`, `sources` | As before, see [BLOCKS-EXAMPLE.md](BLOCKS-EXAMPLE.md) |

`results.json` holds `results` (seconds by timer, `null` = not stopped) and `revision`.

## slides/&lt;id&gt;.json

| Field | Meaning |
| --- | --- |
| `id` | File name: letters, digits, `-`, `_`, at most 64 characters, unique without regard to case. Other ids are replaced when reading. |
| `picture` | Optional full-slide picture, a media path |
| `background` | Optional `{"color": "#RRGGBB"}`, shown when there is no picture; default black |
| `notes`, `hidden`, `figmaId` | Speaker notes (Markdown bold and italic), skipped while presenting, Figma node |
| `blocks` | Elements on the slide, the last one in front |
| `animations` | Steps in the order they run |
| `transition` | How this slide replaces the one before, see below. Without it, the cross-fade from the settings. |
| `advanceAfterMs` | Optional: goes on to the next slide by itself this long after the last step. Without it, on click. |

### Elements

An element is a block (see [BLOCKS.md](BLOCKS.md)). Every block has a lasting `id`, a `type`, `x`, `y`, `w`, `h` and
optionally `rotation` (degrees, clockwise) and `opacity` (0 to 1). Everything else depends on the type and is in
`properties`:

| `type` | `properties` |
| --- | --- |
| `text` | `text` (markup, see below), `style`, `wrap` |
| `shape` | `shape` (`rectangle`, `ellipse`), `color` (inside), `stroke`, `radius` |
| `line` | `stroke`, `flipped` (bottom left to top right), `startCap`, `endCap` (`none`, `arrow`). Runs from corner to corner of its frame; `h` is 0 for a horizontal one. |
| `image` | `media` (path), `fill` (`fill` or `fit`: how the picture fits its frame, not a color), `crop`, `radius` |
| `timer`, `timerResult`, `screen` | see [BLOCKS-EXAMPLE.md](BLOCKS-EXAMPLE.md) |

- `stroke` is `{"color", "width", "dash"}`. The outline of a shape lies inside its frame.
- `style` is `{"font", "weight", "size", "color", "letterSpacing", "align"}`, for `text` also `verticalAlign` (`top`,
  `middle`, `bottom`) and `lineHeight` (percent of the font size, default 120).
- `crop` is `{"x", "y", "w", "h"}`: the shown part in percent of the picture. Without it, the whole picture.
- Text markup: lines are separated by `\n`; `**bold**`, `_italic_`, `[colored]{#C7ED16}`; a line starting with `- ` is a
  bullet. A backslash before `* _ [ ] \` shows the character itself.
- `wrap` is `{"width", "breaks"}`, written by the Mac app: where it wrapped the text, as positions in the text without
  markup (UTF-16 units). The web version breaks lines there, so both look the same. It only counts while `width` equals
  the block's `w`.

**Older flat form:** blocks used to have these fields next to `x` and `y`, without `properties`. Both apps read that form
and write the new one. Online presentations still store the flat form, because older versions of the apps read those rows
too. Only a block for which the flat form would be ambiguous (unknown shared fields, or a property named like one) is
stored there with `properties`.

### Animation steps

| Field | Values |
| --- | --- |
| `id`, `element` | Own id; id of the element. A step whose element does not exist is skipped. |
| `kind` | `in` (appears, invisible before), `out` (disappears), `change` (goes to `to`), `emphasis`. Steps of an unknown kind are skipped. |
| `effect` | For `in` and `out`: `fade`, `move` (from or to outside the slide), `scale`, `wipe` (uncovered or covered from an edge). For `emphasis`: `pulse`, `dim` (all others get darker until the next click). Unknown: `fade` or `pulse`. |
| `trigger` | `click`, `withPrevious`, `afterPrevious` |
| `direction` | `left` (default), `right`, `top`, `bottom`: the side a `move` comes from or goes to, the edge a `wipe` starts or ends at |
| `durationMs`, `delayMs` | Default 400 and 0 |
| `curve` | `linear`, `easeIn`, `easeOut`, `easeInOut` (default), `spring` |
| `to` | Only for `change`: `dx`, `dy` in percent of the slide, `scale` and `opacity` as factors. Always relative to the element as it was designed, not to the step before. Missing values stay as they are. |
| `byPart` | Only for `in`: the lines of a text appear one by one. The first uses the step's own trigger; the others each wait for a click, or follow by themselves if the step does not start with a click. |

Each `click` opens a new group; steps before the first click run by themselves after the slide has appeared. "Next" ends a
running group at once, otherwise starts the next one, and after the last one changes the slide. "Back" returns to the
state before the last group without animating. Mac and web follow the same rules and test them with
[animation-cases.json](animation-cases.json).

### Transitions

| Field | Values |
| --- | --- |
| `effect` | `none`, `fade` (default), `push` (pushes the old slide out), `cover` (slides over it), `wipe` (uncovered from an edge), `magic` (blocks on both slides move to their new place, all others fade). Unknown: `fade`. |
| `direction` | `left`, `right` (default), `top`, `bottom`: the side the new slide comes from |
| `durationMs` | Default: `fadeMs` of the settings |
| `curve` | As for animation steps |

- In a magic move, blocks with the same `id` and `type` belong together. Of the others, those of the same type with the
  same content do, if there is only one of them on either slide. Blocks that are invisible at that moment do not count.
- The move starts from the old slide after its last step and ends with the new one before its first. Steps that run by
  themselves begin when the transition has ended.
- Going back plays the transition of the slide that is left backwards. A jump by number cross-fades.

Mac and web follow the same rules and test them with [transition-cases.json](transition-cases.json).

## Nothing gets lost

- Fields, element types and values an app does not know are kept at every level and written back.
- A list or dictionary entry that cannot be read goes to `unreadable` in the same object, by the field it comes from
  (`"unreadable": {"blocks": [5]}`).
- A slide file that is damaged or missing becomes an empty slide with a message. As long as nobody edits it, its content
  is written back unchanged. After an edit the original is in `damaged/<id>.json`. While there is damage, unused media
  stay in the file.
- A broken ZIP entry is kept packed in `damaged/<name>.raw`.

## Older files

Files with one `project.json` and pictures in `slides/` still open completely and are saved in the new format. The Mac
app first keeps the original once in its backups (`Original im alten Format.cuedeck`). App versions from before this
format cannot open the new files.

## Working folder (Mac)

While a presentation is open, its unpacked files are in Application Support, `Cuedeck/Working/<random id>/`:

| File | Contents |
| --- | --- |
| `content/` | The files above. A change writes only those whose content changed. |
| `record.json` | Project id, path of the `.cuedeck` file, hashes of the states Cuedeck wrote to it |
| `sync.json` | Only for online presentations: the last common state, belonging to `content/` |
| `lock` | Held while the presentation is open, also seen by a second running copy of the app |

- The `.cuedeck` file is written on ⌘S, on closing, and after 10 seconds without a change (at most 5 minutes after the
  first one).
- A folder that is left over belongs to a crash. If the `.cuedeck` file is one that Cuedeck wrote, the folder's newer
  state is taken over. If the file was changed elsewhere, the file counts; if the folder also has changes that are in no
  file, the app asks, and the other state is kept as a backup.
- Presentations that were never saved open again after the next launch.
- A proper close removes the folder.
