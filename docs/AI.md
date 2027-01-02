# Working with Claude and ChatGPT

Cuedeck has an interface for AI apps (MCP). The AI works directly in the running app: every change is visible at once,
is one undo step (⌘Z) and is saved: to the working folder at once, to the file after a few quiet seconds. The user drops the exported slides in a folder and gives the AI the
folder and the Figma link; the AI does the rest.

## What the user prepares

1. Export all slides from Figma as PNG at 2x (3840 × 2160), named by slide number (`01.png`, `02.png`, …).
2. Hide the placeholder layers of timers and results for the export. They stay in the Figma file.
3. Name the placeholder layers in Figma:

| Layer name | Block |
| --- | --- |
| `cuedeck/timer/Google Maps` | running timer "Google Maps" (text layer: position, font, size, color, alignment) |
| `cuedeck/ergebnis/Google Maps` | stopped time of the same timer (text layer) |
| `cuedeck/bildschirm/1` | iPhone 1 (rectangle: position, corner radius) |

Speaker notes come from Figma Slides, including bold and italic text. Skipped slides become hidden slides.

## Slides without Figma

The AI can also design slides itself: `add_slides` makes blank slides with a background color, text, shapes, lines,
arrows and images. An image is named by the path of its file, so a folder of pictures can be turned into slides. A copied
slide keeps the ids of its elements; an element that is the same on two slides should have the same id on both.
Without a height, a text becomes as high as its lines and a picture keeps its shape.

`add_slides` and `update_slides` also take the animation steps of a slide, always as the whole list in order. A step that
names a missing element or an unknown value is refused, and nothing is changed. `render_slides` shows slides after their
last step, or with `step` after that many clicks.

Both tools also take a `transition` and `advanceAfterMs` for going on without a click (-1 waits for a click again). For a
magic move, a slide is copied with `copyOf` and its blocks are changed; they keep their ids. `check_presentation` tells if
a magic move finds nothing to move. Transitions do not show in pictures of slides.

## Setup

The AI app starts the Cuedeck program with `--mcp`. Replace the path with the place of an app that contains this
interface, for example the build from Xcode.

Claude (`~/Library/Application Support/Claude/claude_desktop_config.json`):

```json
{ "mcpServers": { "cuedeck": { "command": "/Applications/cuedeck.app/Contents/MacOS/cuedeck", "args": ["--mcp"] } } }
```

ChatGPT for Mac (`~/.codex/config.toml`):

```toml
[mcp_servers.cuedeck]
command = "/Applications/cuedeck.app/Contents/MacOS/cuedeck"
args = ["--mcp"]
```

Restart the AI app afterwards. It also needs its Figma connector to read the Figma file.

## Tools

| Tool | Purpose |
| --- | --- |
| `get_guide` | The whole procedure for the AI, with the script that reads Figma |
| `list_presentations`, `open_presentation`, `create_presentation` | Find, open, create |
| `get_presentation` | Slides, notes, blocks, animations, timers, devices, keys |
| `import_slides` | New pictures; with Figma ids slides are found again after slides were added or moved |
| `add_slides` | New slides: blank with a background color and any elements, or copies of a slide |
| `apply_figma` | Notes, skipped slides and blocks from Figma |
| `update_slides`, `arrange_slides`, `update_settings` | Everything by hand |
| `render_slides`, `check_presentation` | Look at slides, find mistakes |
| `list_backups`, `restore_backup` | Go back |

## Limits and safety

- Nothing can be changed while presenting or in a presentation shared for viewing only.
- There are no tools for deleting online presentations or sharing links.
- Imports, reordering and restoring save a backup first; a series of smaller changes gets one every five minutes. The
  last ten per presentation are kept: **Präsentation › Sicherungen zeigen**. The same folder keeps the original of a file in the old
  format, and the state that was not chosen after a crash.
- Because of the app sandbox, Cuedeck asks once per folder before it reads the files an AI names.

## How it is built

- `cuedeck --mcp` is a second, windowless process of the same program (`AssistantBridge`). It speaks MCP on standard
  input and output, answers the tool list itself and passes tool calls to the running app, which it opens if needed.
- Bridge and app talk over a Unix socket in the sandbox container (`AssistantSocket`), so there is no network port. Only
  processes of the same user are accepted.
- Both kinds of MCP clients work: those that start with `initialize` and the stateless ones.
- Texts for the AI are in `cuedeck/Resources/Assistant/`: `tools.json`, `guide.txt`, `instructions.txt`. The layer rules
  in `guide.txt` and in `FigmaSlide.swift` must match.
- What the tools and the guide say about block types comes from the block definitions (`AssistantBlocks`, see
  [BLOCKS.md](BLOCKS.md)): `{{block}}` in `tools.json` and `{{types}}` in `guide.txt` are filled in when the bridge starts.
