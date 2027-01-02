# CLAUDE.md

Guidelines for working on Cuedeck. Read this before changing code or docs.

## Project

Cuedeck is a native macOS document app (Swift, SwiftUI) for presentations with live content:
PNG or SVG slides exported from Figma, plus live blocks on top (timers, timer results, live iPhone screens).
First use: a school presentation on 2027-01-07. Feature freeze: 2027-01-03.

- Handover and current status: `docs/STATUS.md` (read first)
- Requirements: `docs/REQUIREMENTS.md` (F1–F25, N1–N10)
- Claude and ChatGPT: `docs/AI.md`
- File format and working folder: `docs/FILE-FORMAT.md`
- Block JSON format: `docs/BLOCKS-EXAMPLE.md`
- Phases and status: `docs/IMPLEMENTATION_PLAN.md`
- Current state and decisions: `README.md`

## Build

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild \
  -project cuedeck.xcodeproj -scheme cuedeck -configuration Debug \
  -destination 'platform=macOS' -derivedDataPath /tmp/cuedeck-dd build
```

`xcode-select` points to the Command Line Tools on this Mac, so prefix Xcode tools with `DEVELOPER_DIR` as above.

`scripts/test-animations.sh` tests the animation and transition logic (`SlideTimeline`, `SlideChange`); the web tests run the same cases.

- macOS 26.6 target, Swift 5 language mode, `MainActor` as default actor isolation, approachable concurrency.
- The project uses Xcode's folder format (`project.xcproj`): any file under `cuedeck/` is part of the app
  automatically. Never edit the project file to add sources.
- No third-party dependencies except Sparkle (app updates) and supabase-swift (online presentations). Otherwise use Apple frameworks only
  (e.g. ZIP is implemented in `Document/ZipArchive.swift`).
- Josia handles version control. Do not commit, push or create branches unless asked.

## Architecture

| Folder | Contents |
| --- | --- |
| `App/` | App entry point, scenes, menu commands |
| `Document/` | `.cuedeck` file format: `CuedeckDocument`, `DeckPackage`, `ProjectModel`, `Slide`, `Block`, `ZipArchive`; working folder: `WorkingCopy`, `DocumentSaving` |
| `Start/` | Start window: recent local and online presentations, new, open, shared link, account |
| `Commands/` | The one list of all commands (`EditorCommands`) behind menus, floating bar and search; editor modes |
| `Editor/` | Window state (`EditorState`) and actions (`EditorActions`), floating bar, block editing, inspector, animation steps |
| `Views/` | Editor window (`DocumentView`, `SlideCanvas`) |
| `Slides/` | Slide rendering: `SlideStage` (editor stage + block overlay), `SceneStage` (stage while presenting, with transitions), `DeckWebView`, `SlideView` |
| `Blocks/` | Everything on a slide, one folder per type behind `BlockDefinition`; shared code never asks for a type (see `docs/BLOCKS.md`) |
| `Presentation/` | Running presentation: controller, session/windows, projector and presenter views, key routing, timers, bitmap cache |
| `Sources/` | Live picture sources: `SourceHub` and `LiveFeed`s for screen blocks, `VideoSource`s for the lab |
| `Online/` | Account, online presentations, sharing and sync (see `docs/ONLINE.md`) |
| `Assistant/` | Interface for Claude and ChatGPT: MCP bridge process, tools, backups (see `docs/AI.md`) |
| `Lab/` | Throwaway prototypes (Window › Prototyp-Labor, ⇧⌘L) |

Key principles:

- One state, many views: projector, presenter view and editor read the same document model.
  Navigation and timers live in `PresentationController`.
- Block positions and sizes are percentages of the 1920 × 1080 slide.
- The projector and presenter view show pre-rendered bitmaps (`SlideImageCache`), never live WebKit SVGs,
  because Figma's full-slide blur filters are too slow to redraw on every slide change.
- A command of the editor gets one entry in `EditorCommands`, never its own menu item or button.
- Key bindings are a table in `KeyRouter`, not scattered checks, so they can become configurable (F19).
- The file format must stay backward compatible: new fields are optional, and model types read and write through
  `FieldReader` and `FieldWriter`, so unknown fields survive. Repeat changes in `web/src/lib/project.ts` and
  `docs/FILE-FORMAT.md`.

## Language

- Everything in the repository is English: identifiers, comments, log messages, docs, file names, commit messages.
- Exception: user-facing UI strings (button titles, labels, menu items, messages shown in the app) are German,
  written directly as string literals in code. The app is used in German; there is no String Catalog.
- Talking to Josia in chat happens in German; that does not apply to the repository.

## Code style

- Format with Apple's `swift format` (bundled with Xcode 16+) using `.swift-format` in the repo root:

  ```sh
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
  xcrun swift-format format --in-place --recursive cuedeck
  xcrun swift-format lint --recursive cuedeck
  ```

- 4-space indentation, 120 characters per line.
- One primary type per file, file named after it. Group with `// MARK: - Section` only when a file has
  several distinct parts.
- Order inside a type: properties, init, public API, private helpers.
- Descriptive names. Single letters only for loop indices, coordinates and trivial closures (`$0`).
- Prefer `let`, value types for the model, `final class` for reference types.
- Model types are `nonisolated` and `Codable`, `Equatable`. Observable state uses `@Observable`;
  mark non-UI state `@ObservationIgnored`.
- No force unwraps (`!`) except for real invariants; prefer `guard` with early return.
- Errors shown to the user are `LocalizedError` with a localized description.
- Use `Logger` (subsystem `ch.josia.cuedeck`) for diagnostics, not `print`.
- Remove dead code instead of commenting it out.

## Comments

- Comment only what the code cannot say: the reason, a constraint, a non-obvious trade-off or workaround.
- Do not restate the code, do not narrate changes, do not leave TODOs without context.
- `///` doc comments only for API whose meaning is not obvious from its name and type.
- No file header comments (`// File.swift // cuedeck`), no phase numbers, dates or ticket IDs in code.
  Requirement IDs (F1–F25) belong in docs, not code.

## Docs

- Keep `README.md` (status table, what works, key bindings, decisions) up to date when a phase or feature changes.
- Update `docs/STATUS.md` whenever a phase, a decision or an open item changes.
- Record notable technical decisions in the README's decisions table: date, topic, decision and reason.
- Plain, short sentences. Markdown tables for structured data.

## Before you finish

1. Code builds with the command above, without new warnings.
2. `swift-format lint` reports nothing for the files you touched.
3. No German text in code except user-facing UI strings.
4. README updated if behavior changed.
