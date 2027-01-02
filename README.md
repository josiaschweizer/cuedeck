# Cuedeck

Native macOS app (Swift, SwiftUI) for presentations with live content: PNG or SVG slides from Figma plus live blocks (timers, timer results, live iPhone pictures). First use: the FindMySpot school presentation on **2027-01-07**. Finished and tested by **2027-01-06**.

More documents:

- [docs/STATUS.md](docs/STATUS.md) – handover: current state, decisions, open items (read first)
- [CLAUDE.md](CLAUDE.md) – code guidelines (language, style, comments, build)
- [docs/REQUIREMENTS.md](docs/REQUIREMENTS.md) – full requirements analysis (F1–F25, N1–N10, data model, iPhone sources, scope)
- [docs/IMPLEMENTATION_PLAN.md](docs/IMPLEMENTATION_PLAN.md) – phases, schedule, risks, open items with status
- [docs/FILE-FORMAT.md](docs/FILE-FORMAT.md) – the `.cuedeck` file, the working folder, fields for elements and animations
- [docs/BLOCKS.md](docs/BLOCKS.md) – the interface behind all elements, adding a type, what a plugin would still need
- [docs/BLOCKS-EXAMPLE.md](docs/BLOCKS-EXAMPLE.md) – blocks, timers and sources as JSON, with example file [docs/blocks-example.json](docs/blocks-example.json)
- [docs/AI.md](docs/AI.md) – working with Claude and ChatGPT: setup, layer names in Figma, tools
- Online originals in German (Claude Docs): requirements https://claude.ai/artifact/NEJgPqfKPsdQyayAgUFriR · implementation plan https://claude.ai/artifact/PKWYLGHuTjvNFNS751JVLG

## Status (2026-12-19)

| Phase | Status |
| --- | --- |
| 0 · Risk prototypes (USB, AirPlay window, SVG) | done and tested |
| 1 · Document and file (.cuedeck, import, notes, autosave) | done |
| 2 · Presenting (projector, presenter view, navigation, fade) | done, performance fixes in, Josia is testing |
| 3 · Timers and live picture on slides | done (clean build), **test by Josia pending** |
| Code cleanup (CLAUDE.md, formatting, English) | done |
| 4 · Editor (palette, inspector), key bindings (F19), hide slide | done (clean build), **test by Josia pending** |
| 5 · Real deck (positions from Figma, slides 02/22/32) | open |
| 6 · Dress rehearsal in the classroom (01-05 – 01-06) | open |

### What works

- Document app with its own file type `.cuedeck` (type id `ch.josia.cuedeck.project`, MIME `application/x-cuedeck`). Save with ⌘S, autosave afterwards. Finder shows "Cuedeck-Projekt".
- Start window (at launch, after closing the last presentation, ⇧⌘O): recent files (laptop icon) and online presentations (cloud icon) in one list, new presentation, open file, shared link and account. Presentations opened before are listed without internet too. Code in `cuedeck/Start/`.
- **Claude and ChatGPT** can do everything in the running app: import exported slides, design slides with all elements, take over notes and blocks from Figma, set up timers and keys, look at slides and check for mistakes. Backups are saved before. See [docs/AI.md](docs/AI.md).
- Import slides (menu **Folie** or ⌘K): several PNGs or SVGs or a folder, ordered by file name.
- **Editor window**: slides on the left, the slide in the middle, a small floating bar below it. Three modes change only the view, never the presentation; the last one is used again:
  - *Einfach* (⌘1): slide and notes, no inspector, a bar with the basics.
  - *Design* (⌘2): all tools, an inspector for the selection; notes behind a button at the bottom.
  - *Animation* (⌘3): the steps of the slide in place of the notes; the inspector has the settings of the step, or the transition if nothing is selected.
- **Floating bar**: selection, text, shapes, image, live blocks, search and modes. Keys while the slide has the focus: V selection, T text, R rectangle, O ellipse, L line, ⇧L arrow, B image. A tool is then drawn on the slide (⇧ square, or 45 degree steps for lines), placed with a click, or put in the center with ↩; Esc puts it away. Dragging a tool onto the slide works too.
- **Search** (⌘K): inserts blocks, runs every command, jumps to slides by number, text or notes, finds timers and devices. ↑ ↓ choose, ↩ runs, Esc closes. Recent entries come first.
- Replace a slide: right-click a slide in the list or menu **Folie › Folienbild ersetzen …**, pick one PNG or SVG. Only the picture changes; notes, hidden flag and blocks stay. Thumbnail, editor and a running presentation update right away.
- Present with ⌘↩ (toolbar or menu "Präsentation"), starting at the current slide.
- Projector: borderless full screen on the second screen (otherwise the main screen), black, fitted to 16:9, cursor hidden, cross-fade (default 300 ms from `settings.fadeMs`).
- Presenter view: large current slide, small next slide, notes, clock, elapsed time, counter "12 / 33", swap screens. Bold and italic text in notes (Markdown, as Figma writes it) is shown as such. Both editors show it too: a click on the notes edits the text, ⌘B and ⌘I (Ctrl in the browser on other systems) format the selection. The line between slide and notes can be dragged, a double click resets it; the Mac app and the browser each remember the height.
- Connecting or disconnecting a screen rearranges the windows automatically.
- Hide a slide: right-click in the slide list, **Folie › Folie ausblenden** or ⌘K. Hidden slides are dimmed with an eye icon in the list and skipped while presenting (a direct jump with number + ↩ still reaches them).
- Prototype lab (menu Window › Prototyp-Labor, ⇧⌘L): iPhone via USB, window capture (AirPlay), SVG comparison native vs. WebKit.
- **Blocks** (phase 3) form a live layer above the slide, positioned in percent of the 16:9 stage, identical at any resolution. They cross-fade with the slide while the live picture keeps running. Visible in the editor (static), on the projector and in the presenter view (current and next slide).
- **Timer block:** stopwatch without limit, displayed as m:ss. Every timer belongs to a group; the group's start key starts all its timers, each timer has its own stop key (pressed again, the timer resumes from the stopped time; the result only counts from the next stop), reset per group. State is central in `TimerStore`, so projector and presenter view show exactly the same time. Text style (font family, weight, size, letter spacing, color, alignment) comes from the file in slide pixels.
- **Result block:** shows a timer's stopped time on another slide, "?:??" before that. Results are saved immediately when stopped (journal file, see decisions). "Ergebnisse zurücksetzen …" in the Präsentation menu (editor) and as a button in the presenter view, both with confirmation.
- **Screen block:** shows a source slot live (iPhone via USB or window capture, e.g. AirPlay), fill mode `fill`/`fit`, corner radius and an optional Dynamic Island capsule adjustable. The picture extends 1 slide pixel past the block on every side and uses circular corners like the SVG, so no hairline of the slide's placeholder shows between picture and phone frame. Each slot has a main and a fallback source, switchable by key. Connects by itself when plugged in (otherwise retries every 2 s). Several blocks and views share one capture per source. Without a signal: "nicht verbunden".
- The presenter view also shows all timers (running in green, stopped in bold) and the state of each source slot (connected, USB/window, device name, fallback active).
- **Designing slides:** "Neue Folie" below the slide list (⇧⌘N) adds a blank slide with a background color. Slides can be duplicated, deleted (right-click or menu **Folie**) and reordered by dragging in the list. Slides with a picture from Figma take the same elements on top.
- **Elements** come from the floating bar or the search: text, rectangle, ellipse, line, arrow, image, timer, result, screen. Pictures (PNG, JPEG, SVG and others) and text can also be dropped or pasted.
  - Text is written on the slide (double click or ↩), with several lines, bullets ("- ") and bold, italic or colored words (⌘B, ⌘I or the inspector). Meanwhile all keys belong to the text; Esc ends writing.
  - Lines and arrows are changed by dragging their ends, ⇧ keeps them at steps of 45 degrees.
  - A double click on a picture crops it: the handles move the frame, dragging moves the picture behind it.
- **Selecting and arranging:** click, ⇧ click or a frame drawn on the empty slide. Move and resize with snapping to the slide and to other blocks (⌥ off), arrow keys 1 px (⇧ 10 px), ⌘D duplicates, ⌫ deletes, ⌘C ⌘X ⌘V within a slide, to other slides and other presentations. Align, distribute, bring forward and back in the inspector and the menu **Anordnen**. A new timer or screen block uses the first timer or device of the project, or creates one. Every action is one undo step.
- **Inspector** (right side panel, ⌥⌘I): shows what fits the mode and the selection. *Design*: position and size in slide pixels, the properties of the selected block's type, order, alignment and opacity, for a timer or result also its timer and group (names and keys), and a list of all elements on the slide with the front one first; without a selection the slide's background. All timers and groups, and the device numbers of the presentation, open from there, from the menu **Präsentation** or with ⌘K. Changes apply at once and are saved in the document; text fields apply on ↩ or when leaving the field, color wells after a short pause, so typing is not one undo step per letter.
- **Animations** (mode *Animation*): blocks appear, disappear, move, change size or opacity, pulse, or dim the others. Each step starts on click, with or after the step before, and has a duration, delay and curve. Texts can appear line by line. Steps are reordered by dragging; "Vorschau" plays them on the slide. Numbers on the slide show which click animates a block. The target of a movement is a violet frame that can be dragged.
- While presenting, "next" runs the steps before it changes the slide; during a running step it only ends that step. "Back" goes back one step. The presenter view shows "Schritt 2 von 5" and what the next press brings.
- **Transitions** (mode *Animation* without a selection, *Übergang zu dieser Folie*): every slide can come in by cross-fade, push, cover, wipe, magic move or without any, with its own direction, duration and curve. Without a setting the cross-fade of the presentation is used. "Auf alle Folien anwenden" copies the transition to all slides, "Vorschau" plays it on the slide. A small symbol in the slide list marks slides with a transition.
- **Magic move** («Zauberbewegen»): blocks that are on both slides move to their new place and change size, opacity, color, corner radius and font size on the way; all others fade. Easiest way: duplicate a slide and change the copy. Blocks belong together by their id, otherwise by the same content if it is there only once. A live iPhone picture goes on while it moves.
- **Going on by itself** (*Weiter zur nächsten Folie*): a slide can go on some time after its last step. A key press always comes first, a black projector stops the clock, and after going back nothing happens by itself. The presenter view shows the time that is left.
- "Next" during a transition shows the new slide at once. "Back" plays the transition backwards, a jump by number cross-fades.
- **Device manager** (menu Window › Gerätemanager …, ⇧⌘I): every iPhone this Mac has seen, with a connected dot. Reorder by dragging or arrows; position N is "Gerät N". New phones are appended, unplugged ones can be removed. Stored app-wide in the user defaults, so a phone keeps its number across replugging and projects. Screen blocks pick "Gerät 1", "Gerät 2", … in the inspector.
- **Settings** (⌘,, menu Cuedeck › Einstellungen): all presentation actions with any number of keys each. "Taste drücken" records the next key, including Esc, Space, Page Up/Down, F5, B and period from a clicker. Keys used by more than one action are marked orange with the other actions listed. "Standard wiederherstellen", "Exportieren …" and "Importieren …" (`settings.json`). The lower part shows the keys of the project in the front window (groups, timers, source slots, reset results) and edits them in that document.
- Blocks can still be loaded from a JSON file via **Präsentation › Bausteine aus JSON laden …** (see [docs/BLOCKS-EXAMPLE.md](docs/BLOCKS-EXAMPLE.md)), handy for positions measured in Figma. Unknown block types and broken entries are skipped instead of making the file unreadable.

### Key bindings

Two levels, both editable in the settings window (⌘,):

- **App-wide** (stored on this Mac, exportable as `settings.json`): actions that work in every project. Defaults:

| Action | Default keys |
| --- | --- |
| Weiter (next) | → ↓ Page Down, Space; left click on the projector |
| Zurück (previous) | ← ↑ Page Up; right click |
| Springen (jump) | number, then ↩ or Enter (e.g. "22" ↩); a number is discarded after 2 s without input |
| Beenden (end) | Esc; discards a typed number first |
| Beamer schwarz / ausblenden | B, period (common "blank screen" keys of clickers); with one screen hides the projector window |
| Bildschirme tauschen | S |

Digits always type a slide number unless a key is assigned to something else.

- **Project** (stored in the presentation, also editable in the inspector): keys of the project's groups, timers, source slots and "reset results". Each can have several keys. They take precedence but only apply while the action makes sense; otherwise the app-wide binding applies. So "1" stops timer 1 during the race and types a slide number otherwise. Example file: G, R, 1, 2, A, D.

| Action (example file) | Key | Only applies when … |
| --- | --- | --- |
| Start group "race" | G | all timers of the group are at 0:00 |
| Stop timer Google Maps / FindMySpot | 1 / 2 | the timer is running |
| Resume a stopped timer | 1 / 2 again | the timer is stopped **and** the current slide shows it |
| Reset group | R | a timer of the group is not at 0:00 |
| Switch source (iPhone A / B) | A / D | the slot has more than one source |
| Reset results | free (`resetResultsKey`) | always, with confirmation |

In the editor, ← → (and ↑ ↓, Page Up/Down, Space) change slides while the slide area has focus; with a block selected, the arrow keys move the block instead. In the notes field and the inspector the arrow keys do not change slides.

## Decisions and findings

| Date | Topic | Decision / finding |
| --- | --- | --- |
| 12-19 | iPhone via USB | Works fine (CoreMediaIO permission `kCMIOHardwarePropertyAllowScreenCaptureDevices` + AVCaptureSession, device as `.external`/`.muxed`). Plugging in and out reconnects automatically. |
| 12-19 | AirPlay | The macOS AirPlay receiver always opens mirroring full screen over the whole Mac. Problematic live (covers presenter view/projector). Window capture code (ScreenCaptureKit) stays in the lab. Idea: leave full screen with ⌃⌘F and check whether capture works behind other windows – only if needed. |
| 12-19 | Two iPhones | Josia currently has only one iPhone. **Open:** test with two iPhones via USB at once (directly on the Mac, no hub). If stable: drop AirPlay and the hotspot entirely. Sources stay interchangeable in code. |
| 12-19 | SVG rendering | **WebKit is the default.** Native (NSImage) renders the Figma filters wrong (darker, paler). Thumbnails in the slide list stay native (fast). |
| 12-19 | Performance | First one WKWebView per slide, which meant 36 WebContent processes and a crashing GPU process. Then one web view per view with all slides. After that 3–5 s hangs per "next": every Figma slide has a full-slide shadow (feGaussianBlur over 1920 × 1080); WebKit needs 90–220 ms per draw in 4K, every time. **Solution:** render each slide once in the background via WebKit at projector resolution (`SlideImageCache`); projector and presenter view only show bitmaps with Core Animation cross-fades; next two and previous slide prepared; re-render on screen changes. The editor still uses a web view (about 0.2 s per change, fine). |
| 12-19 | ZIP | Own ZIP code (`Document/ZipArchive.swift`, Deflate via Apple's Compression framework, own CRC32) instead of ZIPFoundation. Tested: `unzip -t` ok; reads archives from `zip -r`, `zip -D`, `ditto -c -k`; byte-identical. |
| 12-19 | File format | ZIP instead of a macOS package, so it stays one file when sent via Teams/mail. Type conforms to `public.data`/`public.content`. |
| 12-19 | Font | Geist and Geist Mono (v1.10.0, official vercel/geist-font release, SIL Open Font License) are bundled: static TTFs without italics in `cuedeck/Resources/Fonts/` with the license `Geist-OFL.txt`, about 2.4 MB, registered for the app process at launch (`App/BundledFonts.swift`), so nothing has to be installed on the presentation Mac. Blocks pick the family and weight from `style.font` / `style.weight` (matched by face name, so Light is not replaced by ExtraLight). If a font is missing, SF Mono / the system font with the same weight is used. The slide SVGs contain text as paths, so the font only matters for blocks. |
| 12-19 | iPhone in the frame | The live picture is scaled into the "Screen Platzhalter" rectangle from Figma (348 × 748 px, radius 54) with aspect fill. iPhone Pro and Pro Max have the same aspect ratio (about 19.5:9), so both appear the same size and only about 1 % is cropped. Showing them at "real" size was dropped because the projector scale is arbitrary anyway and the two phones would differ. A black Dynamic Island capsule (`"island": true`) is drawn on top, because screen capture does not include it. |
| 12-19 | Slide 2 layout | Positions measured in Figma and taken over exactly (see docs/BLOCKS-EXAMPLE.md). The design had one timer in the center gap; the race needs two, so they are stacked there (72 px Geist Mono Medium, −2 %), colored like the titles above the phones (Google Maps #F3F6EC, FindMySpot #C7ED16). Placeholder without signal: black (like the screen in the slide) with "nicht verbunden" in Geist Mono 22 px. |
| 12-19 | Slide 2 frames in Figma | Phone frames black with a 6 px stroke; the screen placeholder is black without a dashed outline, 348 × 748 px, corner radius 54. The live picture is scaled into exactly this placeholder. |
| 12-19 | Keys | Arrow keys as defaults; clickers with Page Up/Down work with that. Which keys the real clicker sends: open. |
| 12-19 | Version control | Josia handles Git. Claude runs no git commands. |
| 12-19 | Saving results | `FileDocument` saves via AppKit autosave at a time it chooses and rewrites the whole ZIP with all slides. So there are two paths: (1) On stop, a small journal file per project is written first (`~/Library/Containers/ch.josia.cuedeck/Data/Library/Application Support/Cuedeck/Results/<projectId>.json`, atomic, about 1 ms). (2) Then the document changes and Cuedeck triggers an autosave immediately. On open, the journal wins if its `resultsRevision` is higher than the file's (status bar: "Timer-Ergebnisse aus der Sicherung wiederhergestellt"). New fields `projectId` and `resultsRevision` in `project.json`. |
| 12-19 | Live picture on slides | Screen blocks use their own feeds (`USBFeed`, `WindowFeed`) instead of the lab sources: frames go via `AVCaptureVideoDataOutput` or ScreenCaptureKit to one `AVSampleBufferDisplayLayer` per display. Reason: a CALayer can only live in one place, but the same iPhone appears on the projector, "current" and "next" at once. One capture per source; the last frame is kept for new displays. |
| 12-19 | Keys in the project | Timer, group and source keys live in `project.json`. They only apply when the action fits (stop only while the timer runs, etc.), so "1"/"2" and number + ↩ work side by side. |
| 12-19 | iPhone assignment | Bug from the first test: with one iPhone both slots showed the same picture, because equal sources (`{"type": "usb"}`) shared one capture. Now every USB slot without `match`/`deviceId` gets its own capture and its own device: the first iPhone goes to the first slot (order by slot id), the next one to the next slot, otherwise "nicht verbunden". A slot remembers its iPhone and gets it back after replugging. Slots with `match`/`deviceId` take precedence. |
| 12-19 | Resuming timers | Josia's decision: pressing the stop key again resumes a stopped timer from its stopped time (e.g. stopped too early). The saved result is cleared ("?:??"); the new one counts from the next stop. Resuming only works on the slide that shows the timer; elsewhere the key stays a digit, so "32" + ↩ does not restart the timer bound to "2". |
| 12-19 | Fallback source | Switching only by key, no automatic switch: an unexpected picture change in front of the audience would be worse than a visible "not connected" that is switched deliberately. The presenter view shows the state of each slot. |
| 12-19 | Code language | `CLAUDE.md` applies: identifiers, comments, log messages and docs in English; UI strings in German directly in code. The existing code was converted in one cleanup pass after phase 3, together with `swift format` and renaming "Beamer" to "Projector" in code. |
| 12-19 | App icon | Created separately: dark variant with a glass look ("slide and iPhone", calm, frosted glass), colors `#03201C` / `#C7ED16`, in all 10 sizes in the AppIcon set. A document icon for `.cuedeck` is still missing. |
| 12-19 | Where keys live | Rule: actions that refer to something in the project (a group, a timer, a source slot, the project's results) keep their keys in `project.json`, so they travel with the file. Navigation and screen actions (next, previous, jump, end, projector, swap) are app-wide, stored in the user defaults of the Mac (`keyBindings`) and exchanged via `settings.json` (`{"version": 1, "keyBindings": {"next": ["right", …], …}}`). Actions missing from stored or imported settings keep their defaults, unknown key names are dropped. The settings window shows both levels and warns about keys used twice. |
| 12-19 | Several keys per action | Project key fields (`startKey`, `resetKey`, `stopKey`, `switchKey`, `resetResultsKey`) accept a string or an array of strings. One key is still written as a string, so existing files and the example JSON stay unchanged and older builds still read them. |
| 12-19 | Undo | SwiftUI registers an undo step for every write through the `FileDocument` binding (documented in the SDK), so the editor writes once per user action: drags and resizes show a live preview and write on release, text fields write on ↩ or leaving the field, color wells after 300 ms without change. Each write gets an action name ("Baustein verschieben"). Timer results are not part of this (see "Results and undo"). |
| 12-19 | Results and undo | Josia's decision: ⌘Z / ⇧⌘Z never change timer results; only "Ergebnisse zurücksetzen …" clears them. Because SwiftUI turns every document write into an undo step and undo restores whole snapshots, results no longer live in the document value while it is open. `ResultsStore` (one per window) holds them: loaded on open from the file or the newer journal, written on every stop/resume/reset to `ResultsJournal` first, then the document is marked changed with `updateChangeCount` (no undo step) and autosaved. `CuedeckDocument.files` merges the journal's results into results.json when its revision is newer. Crash safety is unchanged: journal on disk within a millisecond. |
| 12-19 | Block registry | `BlockRegistry` now holds `BlockType` entries: title, SF Symbol, default size in slide pixels, a `configure` function in the block's own file (fills defaults, may create a timer or source slot) and the view. The palette lists the registry, so a new block type still needs one file and one entry. |
| 12-19 | Editor layer | Blocks still render through the same `SlideStage` as on the projector. A separate `BlockEditorLayer` on top handles selection, handles and drops, only in the editor and only while not presenting, so the projector never gets edit chrome. Positions stay in percent of the slide; the inspector shows slide pixels like Figma. |
| 12-19 | Device manager | Josia found per-slot sources (main/fallback, name match, device picker) too complicated. Now a simple app-wide device list decides the order: slot N (slots in natural id order, so old `phoneA`/`phoneB` become Gerät 1/2) shows exactly the phone at position N, nothing else, so frames never swap after replugging. The order belongs to the Mac's phones, so it lives in the user defaults, not in project.json. Sources with an explicit `deviceId` or `match` and window sources in older files still work; the UI for them and the AirPlay fallback is gone for now. |
| 12-19 | Screen block background | Read "backing" as the color behind the live picture: new optional `background` (hex) on screen blocks, used for the "nicht verbunden" placeholder and around a "fit" picture; default black. |
| 12-26 | App updates | Sparkle 2 with GitHub releases of the code repo `josiaschweizer/cuedeck`, which Josia made public so Sparkle can download without login (a separate releases repo was the alternative). First third-party dependency, accepted by Josia. Updates stay inactive until the package and the public key are in place, so nothing changes for the presentation on 01-07. Developer ID and notarization are used automatically once available. |
| 12-28 | Online presentations | Supabase with e-mail login, sharing by link, working together per slide (see [docs/ONLINE.md](docs/ONLINE.md)). `supabase-swift` is the second accepted third-party package. The Mac app always works on a local copy, so presenting needs no internet. |
| 12-28 | Interface for AI apps | MCP, written by hand (no further package), as a second windowless process of the app that talks to the running app over a Unix socket. So Claude and ChatGPT use the same tools, changes are visible at once and undoable, and no network port is open. The AI cannot delete online presentations, share links or change anything while presenting (Josia's decision). |
| 12-28 | PNG slides | Slides can be PNG as well as SVG, recognized by content, not by name. A PNG shows exactly what Figma shows and needs no WebKit rendering. The path in the online storage keeps the ending `.svg`, because older files and access rules use it. |
| 12-28 | Slides and Figma | Each slide can store its Figma node id (`figmaId`), so a new export finds its slide again after slides were added or moved. Blocks from Figma have ids starting with `figma-`; Figma decides their position and looks, Cuedeck everything else. |
| 12-28 | Unsaved online changes in the web version | Kept in the browser as a small draft (only changed slides) and merged when the deck is opened again. A failed save followed by a reload lost everything before. |
| 01-01 | Notes field on the Mac | An `NSTextView` instead of `TextEditor`: the Markdown characters stay in the text and are only hidden while the field is not edited, so a click lands in the right place. It writes to the document after a short pause in typing (and before shortcuts, menus, clicks and on leaving the field), because every write is one undo step. |
| 01-01 | File format with one JSON file per slide | One ZIP with `presentation.json`, `results.json`, `slides/<id>.json` and `media/<hash>.<ending>` (see [docs/FILE-FORMAT.md](docs/FILE-FORMAT.md)). A change concerns one small file, a damaged slide does not affect the others, and each picture exists once. This replaces `project.json`; older files are converted when they are opened. |
| 01-01 | Working folder and `FileDocument` | `FileDocument` stays, because it gives undo, tabs, renaming and "Duplicate" for free. It can only write the whole file, so it does that in quiet moments; every change goes to an unpacked working folder on a background queue first. AppKit's own autosave timer is off (`autosavingDelay = 0`). Hidden windows learn about changes late, so quiet saving compares file and folder instead of asking AppKit. |
| 01-01 | Results journal stays | The working folder is written in the background; the journal is on disk before a stop key returns. Merging the two would have made results less safe. |
| 01-01 | Elements are blocks | Text, shapes, lines and images use the existing `blocks` list, so selecting, moving, ids and Figma work the same for all. |
| 01-01 | Every element is an encapsulated block | Josia's requirement. Each type has one definition with everything about it (view, inspector, editing, files, checks, AI description), and shared code never asks for a type. Properties are described as data, so most of the inspector, the checks and the MCP schema build themselves. This is meant to allow plugins later (see [docs/BLOCKS.md](docs/BLOCKS.md)); there is no plugin system. |
| 01-01 | `properties` in the file | What belongs to a type is in its own object instead of next to `x` and `y`. The flat form is still read. Online presentations keep storing the flat form, because older versions of the apps read those rows too. |
| 01-01 | Same line breaks on Mac and web | The Mac app stores where it wrapped a text, and the web version breaks there. Browsers measure text slightly differently, so their own wrapping would differ now and then. |
| 01-01 | Animation as a function of time | `SlideTimeline` computes how every block looks at a moment, instead of starting SwiftUI or CSS animations. All windows show the same state, a step can be ended or taken back at any time, and the rules can be tested without a screen. Blocks keep their views, so a live picture goes on while its frame moves. |
| 01-01 | `change` relative to the design | The target of a movement is stored relative to the block's own place. Moving the block in the editor moves its animation along. |
| 01-02 | Slide change as a function of time | `SlideChange` computes where both slides are at a moment, like `SlideTimeline` for blocks. Going back is the same with the progress running from 1 to 0, which looks calmer than a second effect. |
| 01-02 | Flat stage while presenting | Pictures and blocks of both slides lie in one list (`SceneStage`) instead of one view per slide. Only so can a block move over to the next slide and keep its view; a live picture would start anew otherwise. |
| 01-02 | A change waits for the picture | The old slide stays until the bitmap of the new one is ready, so nothing flashes black. Before, blocks of the old slide vanished at once. |
| 01-02 | Magic move from property descriptions | What can change gradually follows from the kinds of the properties (numbers, colors, areas). Shared code still never asks for a type; only text adds a rule for its line breaks. Anything else, such as other words, fades from one block to the other on the way. |
| 01-02 | One list of commands | Menus, floating bar and search show the same `EditorCommand`s. Before, commands were spread over toolbar, menus and palette; now a new command or block type appears everywhere by itself. |
| 01-02 | Modes instead of tabs | Josia's wish: a calm window with a small bar like in Figma. A mode is a property of the window, not of the file. |
| 01-02 | One file dialog per window | SwiftUI shows only one file importer per view, so the dialog has a purpose (`FilePurpose`) instead of several importers on different views. |
| 01-01 | Editor shows the designed state | Otherwise a block that disappears could not be edited. Thumbnails show the slide after its last step. |
| 01-01 | Text with markup | Bold, italic, color and bullets are stored as markup in one string, as the notes already do. It is readable in the file and easy for AI apps to write. |

## Code structure

Everything under `cuedeck/` is part of the app target automatically.

**Commands/**
- `EditorCommand.swift`, `EditorCommands.swift` – the one list of all commands; menus, floating bar and search read from it. Insert commands come from `BlockRegistry`.
- `EditorMenus.swift` – the menu bar. `CommandSearch.swift`, `SearchPanel.swift` – the search (⌘K). `EditorMode.swift` – the three modes.

**App/**
- `BundledFonts.swift` – registers the bundled Geist fonts at launch.
- `CuedeckApp.swift` – entry point: `DocumentGroup` for `.cuedeck` documents, the "Prototyp-Labor" window (⇧⌘L) and the menus.

**Document/**
- `CuedeckDocument.swift` – `FileDocument` for `.cuedeck`: the open presentation with its media, defines `UTType.cuedeck`.
- `DeckPackage.swift` – the files inside a `.cuedeck` archive: reading (also the older format) and writing.
- `ProjectModel.swift`, `Slide.swift`, `Block.swift`, `PropertyValues.swift`, `SlideAnimation.swift` – data model: settings, timers, sources, results; slides; elements; animation steps and transitions.
- `SlideTimeline.swift` – which steps run together and how every block looks at any moment; no UI, tested by `scripts/test-animations.sh`.
- `SlideChange.swift` – how one slide replaces another, and which blocks belong together in a magic move; tested by the same script.
- `OpenFields.swift`, `JSONValue.swift` – keep fields and values the app does not know.
- `MediaPath.swift`, `SlideID.swift` – names of media by content, slide ids that are safe as file names.
- `WorkingCopy.swift`, `WorkingCopyLeftover.swift` – the unpacked working folder, and what a crash left of it.
- `DocumentSaving.swift` – connects an open window with its working folder: recovery, quiet saving, closing.
- `PackedMedia.swift` – media in packed form, copied when saving.
- `ProjectModel+Editing.swift`, `ProjectModel+Titles.swift` – adding groups, timers and slots with readable ids; labels for the UI.
- `NotesMarkup.swift` – finds bold and italic parts in the notes and sets or removes them; same rules as the web version.
- `KeyList.swift` – one or several key names, read from a string or an array.
- `BlockFrame.swift` – a block's position and size in percent.
- `ResultsJournal.swift` – crash-safe copy of the timer results per project in Application Support.
- `ResultsStore.swift` – the open document's timer results, kept out of the undoable document value; journal first, then the document is marked as changed.
- `DocumentAutosave.swift` – turns off AppKit's autosave timer, writes the file on request and marks the document as changed without an undo step.
- `BlockImport.swift` – "Bausteine aus JSON laden": blocks per slide number, timers, groups, sources.
- `SlideFile.swift` – a slide picture to import; adding and replacing pictures.
- `ZipArchive.swift` – minimal ZIP reader and writer without third-party code (Deflate or Stored, own CRC32).

**Blocks/** (one folder per type behind one interface, see [docs/BLOCKS.md](docs/BLOCKS.md))
- `Interface/` – `BlockDefinition` (everything about one type), `BlockRegistry` (the list of types), `PropertyDescription` with `PropertySections` (properties as data and the inspector built from it), `BlockCheck`, `BlockEditMode`, `BlockContext` (what is live: timers, sources, results, media).
- `Text/`, `Shape/`, `Line/`, `Image/`, `Timer/`, `TimerResult/`, `Screen/` – the types. `Text/` also has the markup (`RichText`), the layout and the text field on the slide; `Image/` the crop mode.
- `Shared/` – used by several types: text style, stroke, fonts, colors, decoded pictures, timer and device pickers.

**Assistant/** (interface for AI apps, see [docs/AI.md](docs/AI.md))
- `AssistantBridge.swift` – the process `cuedeck --mcp`: MCP on standard input and output.
- `AssistantSocket.swift`, `AssistantServer.swift`, `AssistantMessage.swift` – connection between the bridge and the running app.
- `AssistantBlocks.swift` – what the tools and the guide say about block types, from the block definitions.
- `AssistantTools.swift` – runs the tools; every change goes through the open document with backup, undo step and autosave.
- `SlideUpdate.swift`, `FigmaSlide.swift` – new pictures for existing slides; notes and blocks from Figma layers.
- `DeckCheck.swift`, `AnimationCheck.swift`, `TransitionCheck.swift`, `DeckRenderer.swift` – find mistakes; pictures of slides with blocks.
- `DeckBackups.swift`, `FolderAccess.swift`, `OpenDecks.swift` – backups, access to folders, the open document windows.

**Views/**
- `DocumentView.swift` – main window: slide list with thumbnails (hidden slides dimmed), editable slide, and below and beside it what the mode needs; opening, saving and syncing.
- `SlideCanvas.swift` – the slide with the floating bar and the search, keyboard focus. `EditorStatusBar.swift`, `EditorDialogs.swift` – the line at the bottom; file dialog, sheets and questions.
- `ConflictDialog.swift` – asks which state to keep when the file and the working folder both changed.
- `FlowLayout.swift` – wrapping layout for key chips.

**Editor/**
- `EditableSlideStage.swift` – the editor's slide: `SlideStage` plus the editing layer, with a live preview while dragging.
- `SlideListView.swift` – the slide list: new, duplicate, delete, reorder.
- `BlockArrangement.swift` – align, distribute, bring forward and back.
- `DocumentTextView.swift` – base of the text fields for notes and text blocks; changes go to the document, which has the undo.
- `SlideSelection.swift` – the selected blocks and what is being edited on the slide.
- `BlockEditorLayer.swift` – selection, outlines, moving, handles, snapping guides, drop target for tools, files and text.
- `BlockSnapping.swift`, `ResizeHandle.swift` – snapping to slide and block edges, the eight handles.
- `BlockClipboard.swift` – blocks on the pasteboard with their pictures, timers and animations.
- `EditorState.swift`, `EditorActions.swift` – state of a window that is not part of the presentation; everything the user can do in it.
- `AnimationStepsPane.swift`, `AnimationStepForm.swift`, `AnimationPreset.swift` – the steps below the slide, the settings of one step, new steps.
- `AnimationPreview.swift`, `AnimationTargetOverlay.swift` – plays the steps in the editor; the draggable target of a movement.
- `TransitionSection.swift`, `TransitionPreview.swift` – transition and automatic advance of the slide; plays the transition in the editor.
- `FloatingBar.swift`, `ToolLayer.swift` – tools and modes below the slide; drawing a new block.
- `SlideEditing.swift`, `ProjectEditor.swift` – add, move, nudge, duplicate, delete, hide slide; every change through the document binding with an undo name.
- `InspectorView.swift`, `BlockInspector.swift`, `TimerSettingsView.swift`, `DeviceSlotsView.swift` – the inspector; all timers and devices of the presentation in sheets.
- `NotesPane.swift`, `NotesTextView.swift` – notes below the slide with the draggable line, and the text field with bold and italic text.
- `CommitTextField.swift`, `DeferredColorPicker.swift` – inputs that write once instead of per keystroke or per color step.

**Settings/**
- `SettingsView.swift` – settings window (⌘,): app-wide keys, export/import, keys of the front project.
- `GlobalAction.swift`, `KeyBindings.swift`, `KeyBindingStore.swift` – app-wide actions, their keys and defaults, stored in user defaults, `settings.json`.
- `KeyAssignments.swift` – all actions with their keys, for conflict warnings; writes project keys back.
- `KeyRecorder.swift`, `KeyListEditor.swift` – "Taste drücken" and the key chips.
- `ActiveDocument.swift` – the document window that was key last, for the project part of the settings window.

**Slides/**
- `SlideFormat.swift` – SVG or PNG, recognized by content.
- `SlideSurface.swift` – what lies under the blocks: the picture or the background color.
- `DeckView.swift` – the editor's slide picture: PNG natively, SVG in `DeckWebView`.
- `SlideView.swift` – single slide at 16:9, either native (`NSImageView`) or WebKit; contains `SlideWebView` (WKWebView without mouse interaction and without a white background).
- `SlideStage.swift` – the editor's stage: black, 16:9, with the block layer on top.
- `SceneStage.swift`, `SlideScene.swift` – the stage while presenting: a slide with its blocks, and both slides during a change.
- `BlockLayer.swift` – one block as it looks at the moment, used by both stages.
- `BlockOverlay.swift`, `SlideMotion.swift` – the blocks, positioned in percent, as they look at the current moment of the animations.
- `DeckWebView.swift` – one WKWebView with all slides stacked, switched via JavaScript; used in the editor.

**Presentation/**
- `PresentationController.swift` – central presentation state: current slide and step, next/previous (skipping hidden slides), jump by number + Enter, start time, window state.
- `KeyRouter.swift` – key binding table mapping key presses to actions, built from the app-wide bindings and the project's keys; project keys take precedence while the action fits.
- `PresentationKey.swift` – key names ("pagedown", "f5", "g"), recording from a key press, German display names.
- `TimerStore.swift` – central state of all timers (start, stop, reset, results).
- `LivePanel.swift` – timers and source state in the presenter view.
- `PresentationSession.swift` – opens and places the projector and presenter windows, forwards keys and clicks, reacts to screen changes, ends the presentation.
- `ProjectorView.swift` – content of the projector window: slide with transitions, black on "B" with two screens.
- `PresenterView.swift` – presenter view: current and next slide, counter, clock, elapsed time, notes, buttons.
- `SlideImageCache.swift` – renders slides once via a hidden web view at projector resolution into bitmaps, caches the most recent ones and prepares neighbors.
- `SlideBitmapView.swift` – shows bitmaps from the cache in a CALayer.

**Sources/**
- `VideoSource.swift`, `USBDeviceSource.swift`, `WindowCaptureSource.swift` – picture sources of the prototype lab (USB iPhone via CoreMediaIO and AVFoundation, window capture via ScreenCaptureKit).
- `DeviceOrderStore.swift`, `DeviceManagerView.swift` – app-wide order of known iPhones and the device manager window.
- `SourceHub.swift` – source slots of the presentation: active source per slot, one feed per source, automatic connection, switching.
- `LiveFeed.swift`, `USBFeed.swift`, `WindowFeed.swift` – live sources that deliver frames instead of a preview layer; `CaptureSink.swift` and `WindowFrameOutput.swift` receive the frames.
- `FeedTargets.swift`, `FrameFanout.swift` – distribute each frame to all displays of a slot.

**Lab/**
- `LabView.swift` – prototype lab: iPhone via USB, window capture (AirPlay) and SVG comparison native vs. WebKit.

**Resources/Fonts/** – bundled Geist and Geist Mono (static TTF) with their license `Geist-OFL.txt`.

**Assets.xcassets/** – app icon (`AppIcon.appiconset`) and accent color.

Outside `cuedeck/`: `CLAUDE.md`, `.swift-format`, `Cuedeck-Info.plist` (document type declarations), `cuedeck.xcodeproj/`, `docs/`.

## Build and run

- In Xcode: open `cuedeck.xcodeproj`, scheme "cuedeck", "My Mac", ▶ or ⌘R.
- Terminal: `xcode-select` points to the Command Line Tools on this Mac. Either run `sudo xcode-select -s /Applications/Xcode.app` once or build like this:

  ```sh
  DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild \
    -project cuedeck.xcodeproj -scheme cuedeck -configuration Debug \
    -destination 'platform=macOS' -derivedDataPath /tmp/cuedeck-dd build
  ```

- Format: `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun swift-format format --in-place --recursive cuedeck`
- First launch: macOS asks for camera access (USB iPhone) and possibly screen recording (window capture/AirPlay only; restart the app afterwards).
- The many WebContent sandbox messages in the Xcode console (pboard, launchservicesd, RunningBoard) are normal WebKit noise and harmless.
- Do not put `.cuedeck` files into the `cuedeck/` folder (they would end up in the app). Finder hides the extension if "Hide extension" is checked in the save dialog.

## Testing phase 3

1. Build and run (⌘R), open a project with at least 32 slides (or import test slides several times).
2. Menu **Präsentation › Bausteine aus JSON laden …** → `docs/blocks-example.json`. Slide 2 shows two phone placeholders and two timers "0:00", slide 32 shows "?:??" twice.
3. Plug in an iPhone via USB, go to slide 1, ⌘↩. In the presenter view, "iPhone Google Maps" becomes "verbunden" after a few seconds; "iPhone FindMySpot" stays "nicht verbunden" (only one iPhone; it appears only in the first frame).
4. Go to slide 2: the iPhone picture runs live in the left frame, also during the cross-fade; the right one shows "nicht verbunden".
5. **G** starts both timers, **1** stops Google Maps, **2** stops FindMySpot. Projector and presenter view show the same time. Press **1** again: Google Maps resumes from the stopped time, and slide 32 shows "?:??" for it until the next stop.
6. Unplug and replug the iPhone during the presentation: "nicht verbunden", then the picture returns without a click; the presentation keeps running.
7. **A** switches slot A to the fallback source (AirPlay window) and back; the presenter view shows "Ersatzquelle".
8. "32" + ↩: both times are there. **R** resets the timers on slide 2 to 0:00; the results on slide 32 stay.
9. Crash test: stop the timers, immediately run `killall -9 cuedeck` in Terminal, restart the app, open the project → slide 32 shows the times.
10. "Ergebnisse zurücksetzen …" (menu or button in the presenter view) → confirmation → slide 32 shows "?:??" again.

## Testing phase 4

1. Build and run (⌘R), open a project with slides. In the mode *Design* the inspector is on the right, the floating bar below the slide.
2. Search for **Timer** (⌘K, ↩): a timer block "0:00" appears in the slide center and is selected. The inspector now has "Gruppe 1" and "Timer 1".
3. Drag the block: it follows the mouse and snaps to the slide center (pink line). Hold ⌥: no snapping. Drag a corner handle: the size changes.
4. Arrow keys move the block by 1 px, ⇧ + arrow by 10 px; the X/Y fields in the inspector follow. ⌘Z undoes step by step ("Baustein verschieben" in the Edit menu), ⇧⌘Z redoes.
5. Drag **Bildschirm** from the floating bar onto the slide: a phone-sized block appears where it was dropped, with slot "iPhone 1". In the inspector set "Einpassen", radius 0, island off, a background color.
6. Select the timer block: set font Geist, weight Bold, size 120, a color, alignment left. The slide shows it at once.
7. ⌘D duplicates the selected block, ⌫ deletes it, Esc deselects. Clicking empty slide area deselects too.
8. Save (⌘S), close, reopen: positions, sizes and styles are exactly the same.
9. **Folie › Folie ausblenden**: the slide is dimmed in the list with an eye icon. Present from the slide before it: "next" skips it. Unhide via right-click.
10. ⌘, opens the settings. At "Weiter", click "Taste drücken" and press the clicker button (or F5): it appears as a chip. Assign B to "Bildschirme tauschen": both rows warn in orange. Remove it again.
11. "Exportieren …" writes `settings.json`; change a key, "Importieren …" restores it. "Standard wiederherstellen" brings back the defaults.
12. The lower part of the settings shows the open project's keys (e.g. after **Bausteine aus JSON laden …** with `docs/blocks-example.json`: G, R, 1, 2, A, D). Add "pagedown" as a second stop key of FindMySpot; it also appears in **Präsentation › Timer und Gruppen …**.
13. Results and undo: stop a timer while presenting, end the presentation, move a block, press ⌘Z several times. The block goes back, the result on the result slide stays. Only "Ergebnisse zurücksetzen …" clears it.
14. Present (⌘↩): no outlines or handles on projector or presenter view; the editor layer is gone until the presentation ends. The new keys work (e.g. the recorded clicker key goes to the next slide).

## Release and updates

Cuedeck updates itself with [Sparkle 2](https://sparkle-project.org). Releases live as GitHub releases in the public repo
`josiaschweizer/cuedeck` (public). The app reads
`https://github.com/josiaschweizer/cuedeck/releases/latest/download/appcast.xml`, set once as `SUFeedURL` in
`Cuedeck-Info.plist`. Until the Sparkle package is added and `SUPublicEDKey` holds a real key, updates stay off:
no dialog, menu item disabled. Background checks fail silently while the feed does not exist yet.

How it is wired:

- `cuedeck/App/AppUpdater.swift` starts `SPUStandardUpdaterController` (only if configured) and adds
  **Cuedeck › Nach Updates suchen …**. Automatic checks once a day (`SUEnableAutomaticChecks`,
  `SUScheduledCheckInterval` 86400 in `Cuedeck-Info.plist`).
- Sandbox, as in Sparkle's sandboxing guide: `SUEnableInstallerLauncherService` = YES in Info.plist and the mach-lookup
  exceptions `$(PRODUCT_BUNDLE_IDENTIFIER)-spks` / `-spki` in `Cuedeck.entitlements` (set as `CODE_SIGN_ENTITLEMENTS`;
  it also lists sandbox, camera, network client and user-selected files). No downloader service: the app already has
  `network.client`.
- `scripts/release.sh <version> [--dry-run] [--notes "text" | --notes-file path]`: archives a Release build with `MARKETING_VERSION=<version>` and
  `CURRENT_PROJECT_VERSION` = UTC timestamp (Sparkle compares that number), signs, zips, runs Sparkle's
  `generate_appcast` with the private key you paste at the prompt (hidden input; or set `SPARKLE_PRIVATE_KEY`) (downloads the Sparkle tools into `build/sparkle-tools` on first use) builds `Cuedeck-<version>.dmg` with `hdiutil` (app plus an Applications link) and creates the GitHub release
  `v<version>` with the zip, `appcast.xml` and the DMG via `gh`. Sparkle only uses the zip. If a "Developer ID Application" certificate and the notary
  profile `cuedeck-notary` exist, it exports with Developer ID, notarizes and staples automatically; otherwise the app
  keeps its development signature.

One-time setup (Josia):

1. In Xcode: **File › Add Package Dependencies …**, URL `https://github.com/sparkle-project/Sparkle`, rule "Up to Next
   Major" from 2.11.1, add the product **Sparkle** to target **cuedeck**.
2. Create the signing keys once (downloads Sparkle's tools, nothing else):
   ```sh
   mkdir -p build/sparkle-tools/2.11.1 && cd build/sparkle-tools/2.11.1
   curl -fsSLO https://github.com/sparkle-project/Sparkle/releases/download/2.11.1/Sparkle-2.11.1.tar.xz
   tar -xf Sparkle-2.11.1.tar.xz && ./bin/generate_keys
   ```
   The private key stays in the login keychain. Never put it into a repo. Copy the printed public key into
   `SUPublicEDKey` in `Cuedeck-Info.plist`. Back up the private key: `generate_keys -x sparkle-private-key.txt`, store it
   in a password manager, then delete the file. Without it no existing installation accepts updates any more.
3. The repo `josiaschweizer/cuedeck` must stay public, and `gh` must be logged in (`gh auth login`).
4. Optional, with the paid Apple Developer Program: create a "Developer ID Application" certificate in Xcode
   (Settings › Accounts › Manage Certificates) and store notarization credentials once:
   `xcrun notarytool store-credentials cuedeck-notary --apple-id <apple id> --team-id 839PD39AWY`.

A release afterwards is one command: `scripts/release.sh 1.1` (test first with `--dry-run`). Installed apps find it within a day or
via **Nach Updates suchen …**.

Release notes are optional. They become the GitHub release description and, as Markdown, the text in Sparkle's update
dialog. Without them the release says "Cuedeck <version>" and the dialog shows no description.

```sh
scripts/release.sh 1.2 --notes "Gerätemanager speichert die Reihenfolge."
scripts/release.sh 1.2 --notes-file notes/1.2.md
```

Installing:

1. Download `Cuedeck-<version>.dmg` from https://github.com/josiaschweizer/cuedeck/releases/latest and open it.
2. Drag **Cuedeck** onto **Applications** ("Programme"), then eject the disk image.
3. Start Cuedeck from Applications. Later versions arrive through **Cuedeck › Nach Updates suchen …**.

Without Developer ID (first install on another Mac): macOS blocks the first launch. Open **System Settings › Privacy &
Security** and click **Open Anyway** ("Dennoch öffnen"); since macOS 15, right-click › Open no longer bypasses this
([Apple](https://developer.apple.com/news/?id=saqachfa)). Updates installed by Sparkle afterwards open normally.

## Project settings

Everything is set in files, nothing needs clicking in Xcode:

- `cuedeck.xcodeproj/project.xcproj` (new folder format; all files under `cuedeck/` belong to the target automatically):
  - `PRODUCT_BUNDLE_IDENTIFIER = ch.josia.cuedeck`, `DEVELOPMENT_TEAM = 839PD39AWY`, automatic signing, `MACOSX_DEPLOYMENT_TARGET = 26.6`
  - `ENABLE_APP_SANDBOX`, `ENABLE_HARDENED_RUNTIME`
  - `ENABLE_USER_SELECTED_FILES = readwrite`
  - `ENABLE_RESOURCE_ACCESS_CAMERA = YES` (entitlement `com.apple.security.device.camera`)
  - `ENABLE_OUTGOING_NETWORK_CONNECTIONS = YES` (otherwise WebKit often stays blank in the sandbox; the app itself does not use the internet)
  - `INFOPLIST_FILE = Cuedeck-Info.plist` (merged with the generated Info.plist)
  - `INFOPLIST_KEY_NSCameraUsageDescription`, `INFOPLIST_KEY_CFBundleDisplayName = Cuedeck`
  - `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, `SWIFT_APPROACHABLE_CONCURRENCY = YES`, Swift 5
- `Cuedeck-Info.plist` (deliberately outside `cuedeck/`): `CFBundleDocumentTypes` and `UTExportedTypeDeclarations` for `ch.josia.cuedeck.project` / extension `cuedeck`. Must match `UTType.cuedeck` in `Document/CuedeckDocument.swift`.

## Next steps

1. Josia tests phase 3 and phase 4 (sections "Testing phase 3" and "Testing phase 4") and presenting after the performance fix.
2. Find out which keys the real clicker sends and record them in the settings (⌘,).
3. Slide 22, then phase 5: import all 33 slides, take frame positions from Figma, blocks on slides 02, 22, 32.
4. Open: second iPhone for the USB double test, clicker keys, dress rehearsal date, document icon, test on another Mac.
