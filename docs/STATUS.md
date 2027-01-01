# Cuedeck – Status and handover

Read this first. It says where the project stands, what was decided and what is still open, so a new session can
start without questions. Details live in the documents linked at the end.

## Current state (2026-12-19)

- Presentation: **2027-01-07**. Feature freeze: 2027-01-03. Finished and tested by 2027-01-06.
- Phases 0–3 are done:
  - 0 · Risk prototypes: iPhone via USB, AirPlay window capture, SVG rendering (WebKit).
  - 1 · Document and file: `.cuedeck` ZIP format, slide import, notes, autosave.
  - 2 · Presenting: projector, presenter view, navigation, cross-fade, pre-rendered slide bitmaps.
  - 3 · Timers and live picture.
- Phase 3 includes:
  - Timer groups with start, stop and reset keys.
  - Timer results with a crash-safe journal.
  - Screen block showing a live iPhone (or window capture) in a source slot, with main and fallback source.
  - Bundled Geist and Geist Mono fonts in `cuedeck/Resources/Fonts/` (SIL Open Font License, `Geist-OFL.txt`).
  - "Folie ersetzen …" replaces a slide's picture and keeps its notes, hidden flag and blocks.
- Code cleanup is done: `CLAUDE.md`, `swift-format`, all code and docs in English,
  "Beamer" renamed to "Projector" in code (German UI strings still say "Beamer").
- Phase 4 is done (clean build, **test by Josia pending**, steps in the README under "Testing phase 4"):
  - Block editor: palette from the registry (click or drag), select, move, resize, snapping (⌥ off), arrow keys,
    ⌘D, ⌫, undo/redo. Code in `cuedeck/Editor/`.
  - Notes below the slide: bold and italic text, ⌘B / ⌘I, height can be dragged (same as in the web editor).
  - Inspector with tabs Baustein / Timer / Quellen: block geometry in slide pixels, per-type properties and text
    style; groups, timers, source slots and their keys.
  - Settings window (⌘,) with "Taste drücken", several keys per action, conflict warnings, `settings.json`
    export/import. Code in `cuedeck/Settings/`.
  - Hide/unhide slides in the editor (toolbar, context menu, Präsentation menu).
- Interface for Claude and ChatGPT and PNG slides are built (`docs/AI.md`). Tested with a copy of the presentation,
  with an own MCP client and with ChatGPT's command line. Not tested: the folder dialog, the refusal while presenting,
  the Claude app, a run with the live Figma file.
- After phase 4: slide 22.
- Then phase 5 (real deck: all 33 slides, positions from Figma, blocks on slides 02, 22, 32)
  and phase 6 (dress rehearsal in the classroom, 2027-01-05/06, bug fixes only).

- Foundation for designing slides in Cuedeck (2027-01-01), built on Mac and web:
  - New file format with one JSON file per slide, working folder with recovery after a crash, slides without a picture
    (background color), fields for text, shapes, lines, images, animations and transitions (`docs/FILE-FORMAT.md`).
  - Not built yet: tools to create and draw these elements, several selected elements, playing animations. Plan: the Mac
    app designs first, the web version shows everything.
  - Tested with generated files and a separate test copy of the app. **Test by Josia pending.**

## Decisions

| Topic | Decision | Reason |
| --- | --- | --- |
| Language | Chat with Josia in German. Repository (code, comments, logs, docs, commits) in English. UI strings stay German as literals in code; no String Catalog. | The app is used in German; the code stays readable for tools and others. |
| iPhone size | iPhones are scaled to the Figma placeholder frame, not shown at real size. | Projector scale is arbitrary anyway, and two different phones would otherwise differ in size. |
| iPhone assignment | Device manager (⇧⌘I) lists all known iPhones; their order is saved app-wide on this Mac. Slot N shows exactly "Gerät N". | Per-slot source settings were too complicated; frames must not swap after replugging. |
| Resuming timers | Pressing a timer's stop key again resumes the stopped timer (action `toggleTimer`). Its result block shows "?:??" until the next stop. | A timer stopped too early can be corrected live. |
| Fallback source | Switches only by key, never automatically. | An unexpected picture change in front of the audience is worse than a visible "nicht verbunden". |
| Where keys live | Project things (groups, timers, source slots, reset results) keep their keys in the presentation; navigation and screen actions are app-wide on each Mac and exchanged via `settings.json`. Key fields take a string or an array. | Project keys travel with the file; clicker keys belong to the Mac and the clicker. |
| Results and undo | ⌘Z / ⇧⌘Z never change timer results; only "Ergebnisse zurücksetzen …" clears them. Results live in `ResultsStore` and the journal, not in the undoable document value, and are merged into results.json on save. | Josia's decision: a stopped time must never disappear by accident. |
| Undo | Every write through the document binding is one undo step (SwiftUI does this itself), so the editor writes once per action: drags on release, text fields on ↩ or leaving, colors after a pause. | No hand-written undo code, readable undo history. |
| Slide 2 design | In Figma: phone frames black with 6 px stroke; placeholder black without dashed outline, 348 × 748 px, corner radius 54. | The live picture is scaled into exactly this placeholder. |
| Git | Josia handles git. Claude does not commit or push unless asked. | Josia keeps control of the history. |
| Finishing a change | Every change ends with `swift-format format` + `lint` and a clean `xcodebuild` (see `CLAUDE.md`). | Keeps the code consistent and buildable at all times. |

The README's decisions table has the full technical history (performance, ZIP, results journal, fonts, live feeds).

## Open items

- AI interface: enter it in the settings of Claude and ChatGPT, name the placeholder layers in Figma (`docs/AI.md`).
- Run the migration `20261228230000_png_slides.sql`, otherwise PNG slides cannot be uploaded.
- Run the migration `20270101120000_slide_media.sql`. Until then presentations with a slide without a picture, or with
  media other than SVG and PNG, cannot be saved online; the apps say so and keep the changes locally.
- Online presentations (`docs/ONLINE.md`): built in both apps, not yet tested against the real Supabase project.
  The web version runs at https://cuedeck-live.vercel.app.
- Test with two iPhones over USB at once (directly on the Mac, no hub). If stable, AirPlay can be dropped.
- Which keys the clicker sends (then record them in the settings, ⌘,).
- Reordering and deleting slides in the editor (rest of F3, Could).
- Date of the dress rehearsal in the classroom.
- Document icon for `.cuedeck` files.
- Test on another Mac (open a saved `.cuedeck`, permissions on first launch).

## Where to find what

- [README.md](../README.md) – features, key bindings, decisions table, code structure, build, phase 3 test steps.
- [CLAUDE.md](../CLAUDE.md) – guidelines for code, comments, language and docs.
- [docs/REQUIREMENTS.md](REQUIREMENTS.md) – requirements F1–F23, N1–N10.
- [docs/IMPLEMENTATION_PLAN.md](IMPLEMENTATION_PLAN.md) – phases, schedule, risks.
- [docs/AI.md](AI.md) – Claude and ChatGPT: setup, layer names in Figma, tools.
- [docs/FILE-FORMAT.md](FILE-FORMAT.md) – the `.cuedeck` file and the working folder.
- [docs/BLOCKS-EXAMPLE.md](BLOCKS-EXAMPLE.md) – blocks, timers and sources as JSON.
