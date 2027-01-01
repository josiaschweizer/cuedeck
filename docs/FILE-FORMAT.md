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
| `transition` | How this slide appears: `effect` (`none`, `fade`, `push`, `wipe`), `direction`, `durationMs`, `curve`. Without it, the cross-fade from the settings. |

### Elements

Every element has a lasting `id`, a `type`, `x`, `y`, `w`, `h` and optionally `rotation` (degrees, clockwise) and
`opacity` (0 to 1).

| `type` | Fields | Drawn |
| --- | --- | --- |
| `timer`, `timerResult`, `screen` | see [BLOCKS-EXAMPLE.md](BLOCKS-EXAMPLE.md) | yes |
| `text` | `text` (Markdown bold and italic), `style` (also `verticalAlign`, `lineHeight` in percent) | not yet |
| `shape` | `shape` (`rectangle`, `ellipse`), `color` (inside), `stroke`, `radius` | not yet |
| `line` | `stroke`, `flipped` (bottom left to top right), `startCap`, `endCap` (`none`, `arrow`) | not yet |
| `image` | `media` (path), `fill` (`fill` or `fit`: how the picture fits its frame, not a color), `radius` | not yet |

`stroke` is `{"color", "width", "dash"}`.

### Animation steps (not played yet)

| Field | Values |
| --- | --- |
| `id`, `element` | Own id; id of the element. A step whose element does not exist is skipped. |
| `effect` | `fade`, `move`, `scale`, `wipe` |
| `kind` | `in`, `out`, `emphasis` |
| `trigger` | `click`, `withPrevious`, `afterPrevious` |
| `direction` | `left`, `right`, `top`, `bottom` |
| `durationMs`, `delayMs` | Default 400 and 0 |
| `curve` | `linear`, `easeIn`, `easeOut`, `easeInOut` |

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
