# Cuedeck – Implementation plan

As of 2026-12-19 · Source: Claude Doc https://claude.ai/artifact/PKWYLGHuTjvNFNS751JVLG (German original, fully transferred, progress added)

## Starting point

18 days remain until 2027-01-06, about 4 of them holidays. Realistically that is around 12 working days, enough for the 18 Must requirements; Should and Could are dropped.

- **Xcode project:** `/Users/josiaschweizer/dev/cuedeck`, originally an empty SwiftUI app template, now a document app.
- **Configured:** team 839PD39AWY with automatic signing, bundle id `ch.josia.cuedeck`, App Sandbox, Hardened Runtime, macOS 26.6 target, Swift 5 with MainActor as default isolation.
- **Folder format:** The project uses Xcode's new folder format (`project.xcproj`). New Swift files in `cuedeck/` are part of the app automatically, without clicking in Xcode.

## Approach

We build what can fail first, then the race on slide 02 end to end. The editor comes last and as simple as possible.

1. **Risks first.** iPhone via USB, AirPlay window and SVG sharpness are the three points the whole concept depends on. They are settled in the first two days, before time goes into UI.
2. **Presenting before editing.** On 2027-01-07 the projector is what counts. Blocks can live directly in `project.json` at first; the editor (F10, F11) makes that convenient later.
3. **Vertical slices instead of layers.** After every phase a real `.cuedeck` file with the real 33 slides works. That way problems show up early and there is always a demoable version.
4. **One state, many views.** Projector, presenter view and editor read the same document model. Navigation and timers live in a central presentation controller.
5. **Plan a buffer.** 2027-01-05 and 2027-01-06 are reserved for the classroom test and bug fixes, not new features.
6. **Division of work.** Claude writes the code directly in the folder and builds with `xcodebuild`, one phase at a time. Josia tests with iPhone and projector, gives feedback and handles version control (Git).

## Schedule

| Phase | Period | Content | Status |
| --- | --- | --- | --- |
| 0 · Risk prototypes | 12-19 – 12-20 | USB, AirPlay window, SVG | done 12-19 |
| 1 · Document and file | 12-21 – 12-23 | Model, ZIP, import, notes | done 12-19 |
| Christmas break | 12-24 – 12-26 | – | – |
| 2 · Presenting | 12-27 – 12-28 | Projector, presenter view, navigation, fade | done 12-19 (testing) |
| 3 · Timers and live picture | 12-29 – 12-31 | Blocks, timers, results, screen block | done 12-19 (test pending) |
| Code cleanup | 12-19 | CLAUDE.md, formatting, English code and docs | done 12-19 |
| 4 · Editor and keys | 01-02 – 01-03 | Palette, inspector, key bindings, hide slide | done 12-19 (test pending) |
| 5 · Real deck | 01-04 | Positions from Figma, slides 02/22/32 | open |
| 6 · Dress rehearsal, fixes | 01-05 – 01-06 | Classroom test | open |
| Finished and tested | 2027-01-06 | | |
| Presentation | 2027-01-07 | | |

All 18 Must requirements should be in by 2027-01-03; nothing new after that.

## Phases in detail

1. **Risk prototypes (12-19 – 12-20)** – done
    - Switch the project to a document app, file type `.cuedeck` (ZIP), sandbox permissions, camera usage description.
    - iPhone via USB: CoreMediaIO screen capture permission, AVCaptureSession, picture in a window. Measure latency.
    - Capture the AirPlay window via ScreenCaptureKit.
    - SVG: render a real Figma slide natively and scale it up; plan B is WebKit.
    - Acceptance: live iPhone picture at 30 fps with barely any latency; slide sharp at projector size.
2. **Document and file (12-21 – 12-23)**, F1, F9 (data), F20, F21 – done
    - Codable model for `project.json`, read and write ZIP (own ZIP code, no third-party library), autosave via the document system.
    - Import an SVG folder ordered by file name, slide list with thumbnails.
    - Acceptance: 33 SVGs imported, saved, opened on another Mac, everything there. (Not yet tested on another Mac.)
3. **Presenting (12-27 – 12-28)**, F4–F8 – done, Josia is testing
    - Full-screen projector window on the second screen, 16:9 letterboxed, cursor hidden; presenter view on the laptop.
    - Next, previous, number + Enter, 300 ms cross-fade.
    - Central key handling with default bindings as the basis for F19.
    - Acceptance: navigating on the laptop moves the projector immediately.
4. **Timers and live picture (12-29 – 12-31)**, F12, F13, F15–F18, N5 – done 12-19, test by Josia pending
    - Draw blocks on slides (positions in percent), timer groups with start, stop, reset.
    - Save results immediately when stopped; result block with "?:??".
    - Screen block with source slot, main and fallback source, automatic connection and "not connected".
    - Acceptance: race on slide 02 and recap on slide 32 work; blocks still live directly in `project.json`.
5. **Editor and keys (01-02 – 01-03)**, F3, F9, F10, F11, F19 – done 12-19, test by Josia pending
    - Palette from the block registry (click or drag), select, move, resize with handles, snapping, arrow keys, duplicate (⌘D), delete (⌫), undo/redo.
    - Inspector: block geometry in slide pixels, per-type properties and text style; timer groups, timers and source slots with their keys.
    - Settings window (⌘,) with "Taste drücken", any number of keys per action, conflict warnings, export and import `settings.json`. App-wide keys on the Mac, project keys in `project.json` (see README decisions).
    - Hide/unhide slides in the editor, dimmed in the slide list.
6. **Real deck (01-04):** take frame positions from Figma, place blocks on slides 02, 22, 32, assign clicker keys.
7. **Dress rehearsal (01-05 – 01-06):** in the classroom with projector, both iPhones (hotspot only if AirPlay is used) and switching to the fallback source. Bug fixes only.

Reordering and deleting slides (rest of F3) came with the slide editor on 2027-01-01, see [STATUS.md](STATUS.md).

## Risks and fallbacks

| Risk | How we notice | Fallback |
| --- | --- | --- |
| iPhone via USB does not appear as a camera or stutters | Phase 0, prototype | Done: USB works fine |
| Two iPhones at once are unstable | Test with 2 devices (open) and dress rehearsal | One via USB, one via AirPlay window; but AirPlay opens full screen (see README) |
| Figma SVG renders wrong or blurry | Phase 0, real slide | Done: WebKit renders correctly; native too dark. Worst case PDF export from Figma |
| Screen recording permission missing on presentation day | First launch on the presentation Mac | Grant it at the dress rehearsal and do not re-sign the app afterwards |
| Not enough time | Phase 3 not finished by 12-31 | Keep the editor slim, maintain blocks directly in `project.json` |
| Crash during the presentation | Dress rehearsal | Results are saved immediately; restart to the slide in under 5 seconds (N6) |

## What Josia provides

- [x] Go-ahead for phase 0
- [x] Building: Claude builds with `xcodebuild` on the Mac
- [x] Real slides as SVG (1.svg, later all 33 in the Downloads folder)
- [x] Fonts: system font instead of Geist for now
- [ ] Which keys does the clicker send? (for the default bindings; so far arrow keys, Page Up/Down)
- [ ] Get a second iPhone for the two-device USB test
- [ ] Date for the dress rehearsal in the classroom on 01-05 or 01-06
- [x] Git: Josia handles it
