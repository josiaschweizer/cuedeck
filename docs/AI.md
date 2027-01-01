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
| `get_presentation` | Slides, notes, blocks, timers, devices, keys |
| `import_slides` | New pictures; with Figma ids slides are found again after slides were added or moved |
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
- Text, shape, line and image blocks are kept and reported as a hint, because nothing draws them yet.
- Because of the app sandbox, Cuedeck asks once per folder before it reads the files an AI names.

## How it is built

- `cuedeck --mcp` is a second, windowless process of the same program (`AssistantBridge`). It speaks MCP on standard
  input and output, answers the tool list itself and passes tool calls to the running app, which it opens if needed.
- Bridge and app talk over a Unix socket in the sandbox container (`AssistantSocket`), so there is no network port. Only
  processes of the same user are accepted.
- Both kinds of MCP clients work: those that start with `initialize` and the stateless ones.
- Texts for the AI are in `cuedeck/Resources/Assistant/`: `tools.json`, `guide.txt`, `instructions.txt`. The layer rules
  in `guide.txt` and in `FigmaSlide.swift` must match.
