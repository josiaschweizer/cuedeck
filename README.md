# Cuedeck

Native macOS app (Swift, SwiftUI) for presentations with live content: SVG slides from Figma plus live blocks (timers, timer results, live iPhone pictures). First use: the FindMySpot school presentation on **2027-01-07**. Finished and tested by **2027-01-06**.

More documents:

- [CLAUDE.md](CLAUDE.md) – code guidelines (language, style, comments, build)
- [docs/REQUIREMENTS.md](docs/REQUIREMENTS.md) – full requirements analysis (F1–F23, N1–N10, data model, iPhone sources, scope)
- [docs/IMPLEMENTATION_PLAN.md](docs/IMPLEMENTATION_PLAN.md) – phases, schedule, risks, open items with status
- [docs/BLOCKS-EXAMPLE.md](docs/BLOCKS-EXAMPLE.md) – blocks, timers and sources in `project.json`, with example file [docs/blocks-example.json](docs/blocks-example.json)
- Online originals in German (Claude Docs): requirements https://claude.ai/artifact/NEJgPqfKPsdQyayAgUFriR · implementation plan https://claude.ai/artifact/PKWYLGHuTjvNFNS751JVLG

## Status (2026-12-19)

| Phase | Status |
| --- | --- |
| 0 · Risk prototypes (USB, AirPlay window, SVG) | done and tested |
| 1 · Document and file (.cuedeck, import, notes, autosave) | done |
| 2 · Presenting (projector, presenter view, navigation, fade) | done, performance fixes in, Josia is testing |
| 3 · Timers and live picture on slides | done (clean build), **test by Josia pending** |
| Code cleanup (CLAUDE.md, formatting, English) | done |
| 4 · Editor (palette, inspector) and key bindings (F19) | open |
| 5 · Real deck (positions from Figma, slides 02/22/32) | open |
| 6 · Dress rehearsal in the classroom (01-05 – 01-06) | open |

### What works

- Document app with its own file type `.cuedeck` (type id `ch.josia.cuedeck.project`, MIME `application/x-cuedeck`). Save with ⌘S, autosave afterwards. Finder shows "Cuedeck-Projekt".
- Import slides: several SVGs or a folder, ordered by file name. Slide list with thumbnails on the left, slide on the right, notes field per slide below.
- Replace a slide: right-click a slide in the list or menu **Präsentation › Folie ersetzen …**, pick one SVG. Only the picture changes; notes, hidden flag and blocks stay. Thumbnail, editor and a running presentation update right away.
- Present with ⌘↩ (toolbar or menu "Präsentation"), starting at the current slide.
- Projector: borderless full screen on the second screen (otherwise the main screen), black, fitted to 16:9, cursor hidden, cross-fade (default 300 ms from `settings.fadeMs`).
- Presenter view: large current slide, small next slide, notes, clock, elapsed time, counter "12 / 33", swap screens.
- Connecting or disconnecting a screen rearranges the windows automatically.
- Hidden slides are skipped while presenting (the editor has no hide button yet).
- Prototype lab (menu Window › Prototyp-Labor, ⇧⌘L): iPhone via USB, window capture (AirPlay), SVG comparison native vs. WebKit.
- **Blocks** (phase 3) form a live layer above the slide, positioned in percent of the 16:9 stage, identical at any resolution. They cross-fade with the slide while the live picture keeps running. Visible in the editor (static), on the projector and in the presenter view (current and next slide).
- **Timer block:** stopwatch without limit, displayed as m:ss. Every timer belongs to a group; the group's start key starts all its timers, each timer has its own stop key (pressed again, the timer resumes from the stopped time; the result only counts from the next stop), reset per group. State is central in `TimerStore`, so projector and presenter view show exactly the same time. Text style (font family, weight, size, letter spacing, color, alignment) comes from `project.json` in slide pixels.
- **Result block:** shows a timer's stopped time on another slide, "?:??" before that. Results are saved immediately when stopped (journal file plus immediate autosave, see decisions). "Ergebnisse zurücksetzen …" in the Präsentation menu (editor) and as a button in the presenter view, both with confirmation.
- **Screen block:** shows a source slot live (iPhone via USB or window capture, e.g. AirPlay), fill mode `fill`/`fit`, corner radius and an optional Dynamic Island capsule adjustable. The picture extends 1 slide pixel past the block on every side and uses circular corners like the SVG, so no hairline of the slide's placeholder shows between picture and phone frame. Each slot has a main and a fallback source, switchable by key. Connects by itself when plugged in (otherwise retries every 2 s). Several blocks and views share one capture per source. Without a signal: "nicht verbunden".
- The presenter view also shows all timers (running in green, stopped in bold) and the state of each source slot (connected, USB/window, device name, fallback active).
- Blocks come from `project.json` for now, most easily via **Präsentation › Bausteine aus JSON laden …** (see [docs/BLOCKS-EXAMPLE.md](docs/BLOCKS-EXAMPLE.md)). Unknown block types and broken entries are skipped instead of making the file unreadable.

### Key bindings (defaults, central in `KeyRouter`, configurable later via F19)

| Action | Keys |
| --- | --- |
| Next | → ↓ Page Down, Space, left click on the projector |
| Previous | ← ↑ Page Up, right click |
| Jump | number + ↩ (e.g. "22" + ↩); discarded after 2 s without input |
| Esc | discards a typed number, otherwise ends the presentation |
| B | hide/show projector (with two screens: black out the projector) |
| S | swap screens |

Project keys from `project.json` (example file: G, R, 1, 2, A, D) take precedence but only apply while the action makes sense; otherwise the default binding applies. So "1" stops timer 1 during the race and types a slide number otherwise.

| Action (example file) | Key | Only applies when … |
| --- | --- | --- |
| Start group "race" | G | all timers of the group are at 0:00 |
| Stop timer Google Maps / FindMySpot | 1 / 2 | the timer is running |
| Resume a stopped timer | 1 / 2 again | the timer is stopped **and** the current slide shows it |
| Reset group | R | a timer of the group is not at 0:00 |
| Switch source (iPhone A / B) | A / D | the slot has more than one source |
| Reset results | free (`resetResultsKey`) | always, with confirmation |

In the editor, ← → (and ↑ ↓, Page Up/Down, Space) change slides while the slide area has focus; in the notes field the arrow keys do not change slides.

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
| 12-19 | Keys | Arrow keys as defaults; clickers with Page Up/Down work with that. Which keys the real clicker sends: open. |
| 12-19 | Version control | Josia handles Git. Claude runs no git commands. |
| 12-19 | Saving results | `FileDocument` saves via AppKit autosave at a time it chooses and rewrites the whole ZIP with all slides. So there are two paths: (1) On stop, a small journal file per project is written first (`~/Library/Containers/ch.josia.cuedeck/Data/Library/Application Support/Cuedeck/Results/<projectId>.json`, atomic, about 1 ms). (2) Then the document changes and Cuedeck triggers an autosave immediately. On open, the journal wins if its `resultsRevision` is higher than the file's (status bar: "Timer-Ergebnisse aus der Sicherung wiederhergestellt"). New fields `projectId` and `resultsRevision` in `project.json`. |
| 12-19 | Live picture on slides | Screen blocks use their own feeds (`USBFeed`, `WindowFeed`) instead of the lab sources: frames go via `AVCaptureVideoDataOutput` or ScreenCaptureKit to one `AVSampleBufferDisplayLayer` per display. Reason: a CALayer can only live in one place, but the same iPhone appears on the projector, "current" and "next" at once. One capture per source; the last frame is kept for new displays. |
| 12-19 | Keys in the project | Timer, group and source keys live in `project.json` for now (F19 UI follows in phase 4). They only apply when the action fits (stop only while the timer runs, etc.), so "1"/"2" and number + ↩ work side by side. |
| 12-19 | iPhone assignment | Bug from the first test: with one iPhone both slots showed the same picture, because equal sources (`{"type": "usb"}`) shared one capture. Now every USB slot without `match`/`deviceId` gets its own capture and its own device: the first iPhone goes to the first slot (order by slot id), the next one to the next slot, otherwise "nicht verbunden". A slot remembers its iPhone and gets it back after replugging. Slots with `match`/`deviceId` take precedence. |
| 12-19 | Resuming timers | Josia's decision: pressing the stop key again resumes a stopped timer from its stopped time (e.g. stopped too early). The saved result is cleared ("?:??"); the new one counts from the next stop. Resuming only works on the slide that shows the timer; elsewhere the key stays a digit, so "32" + ↩ does not restart the timer bound to "2". |
| 12-19 | Fallback source | Switching only by key, no automatic switch: an unexpected picture change in front of the audience would be worse than a visible "not connected" that is switched deliberately. The presenter view shows the state of each slot. |
| 12-19 | Code language | `CLAUDE.md` applies: identifiers, comments, log messages and docs in English; UI strings in German directly in code. The existing code was converted in one cleanup pass after phase 3, together with `swift format` and renaming "Beamer" to "Projector" in code. |
| 12-19 | App icon | Created separately: dark variant with a glass look ("slide and iPhone", calm, frosted glass), colors `#03201C` / `#C7ED16`, in all 10 sizes in the AppIcon set. A document icon for `.cuedeck` is still missing. |

## Code structure

Everything under `cuedeck/` is part of the app target automatically.

**App/**
- `BundledFonts.swift` – registers the bundled Geist fonts at launch.
- `CuedeckApp.swift` – entry point: `DocumentGroup` for `.cuedeck` documents, the "Prototyp-Labor" window (⇧⌘L) and the "Präsentation" menu with "Präsentieren" (⌘↩).

**Document/**
- `CuedeckDocument.swift` – `FileDocument` for `.cuedeck`: reads and writes the ZIP archive (`project.json` plus `slides/*.svg`), defines `UTType.cuedeck`.
- `ProjectModel.swift` – data model of `project.json` (settings, slides with notes/hidden/blocks, timers, timer groups, source slots, results); tolerant of missing fields.
- `ResultsJournal.swift` – crash-safe copy of the timer results per project in Application Support.
- `DocumentAutosave.swift` – triggers an autosave right after a timer stops.
- `BlockImport.swift` – "Bausteine aus JSON laden": blocks per slide number, timers, groups, sources.
- `ZipArchive.swift` – minimal ZIP reader and writer without third-party code (Deflate or Stored, own CRC32).

**Blocks/**
- `BlockRegistry.swift` – maps `type` to a view; a new block type = a new file plus one entry.
- `BlockContext.swift`, `EnvironmentValues+Blocks.swift` – what blocks need to draw (timers, sources, results) and the stage scale (width / 1920).
- `TimerBlockView.swift`, `TimerResultBlockView.swift`, `ScreenBlockView.swift` – the three block types.
- `BlockText.swift`, `BlockFont.swift`, `Color+Hex.swift` – text styled from `project.json` (font family and weight with system fallback, size in slide pixels, letter spacing, color, alignment).
- `LiveVideoView.swift` – one display of a source slot (its own `AVSampleBufferDisplayLayer`).

**Views/**
- `DocumentView.swift` – main window: slide list with thumbnails, current slide, notes field, keyboard navigation, slide import, starting the presentation.

**Slides/**
- `SlideView.swift` – single SVG slide at 16:9, either native (`NSImageView`) or WebKit; contains `SlideWebView` (WKWebView without mouse interaction and without a white background).
- `SlideStage.swift` – shared slide stage for editor, presenter view and projector: black, 16:9, with the block layer on top (`BlockOverlay`, positions in percent, cross-fades with the slide).
- `DeckWebView.swift` – one WKWebView with all slides stacked, switched via JavaScript; used in the editor.

**Presentation/**
- `PresentationController.swift` – central presentation state: current slide, next/previous (skipping hidden ones), jump by number + Enter, start time, window state.
- `KeyRouter.swift` – key binding table mapping key presses to actions (basis for F19); project keys from `project.json` take precedence while the action fits.
- `TimerStore.swift` – central state of all timers (start, stop, reset, results).
- `LivePanel.swift` – timers and source state in the presenter view.
- `PresentationSession.swift` – opens and places the projector and presenter windows, forwards keys and clicks, reacts to screen changes, ends the presentation.
- `ProjectorView.swift` – content of the projector window: slide with cross-fade, black on "B" with two screens.
- `PresenterView.swift` – presenter view: current and next slide, counter, clock, elapsed time, notes, buttons.
- `SlideImageCache.swift` – renders slides once via a hidden web view at projector resolution into bitmaps, caches the most recent ones and prepares neighbors.
- `SlideBitmapView.swift` – shows bitmaps from the cache in a CALayer, changes via Core Animation cross-fade.

**Sources/**
- `VideoSource.swift`, `USBDeviceSource.swift`, `WindowCaptureSource.swift` – picture sources of the prototype lab (USB iPhone via CoreMediaIO and AVFoundation, window capture via ScreenCaptureKit).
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

1. Josia tests phase 3 (section "Testing phase 3") and presenting after the performance fix.
2. Phase 4: editor (palette, drag, resize, duplicate, delete, inspector), settings window for keys with "press key", `settings.json` export/import, "hide slide" button.
3. Phase 5: import all 33 slides, take frame positions from Figma, blocks on slides 02, 22, 32.
4. Open: second iPhone for the USB double test, clicker keys, dress rehearsal date, document icon, test on another Mac.
