# Cuedeck – Requirements

As of 2026-12-19 · Author: Josia Schweizer · Source: Claude Doc https://claude.ai/artifact/NEJgPqfKPsdQyayAgUFriR (German original, fully transferred)

## Goal and context

Cuedeck is a native macOS app for presentations with live content. It plays SVG slides and puts live blocks on top: timers, timer results and live iPhone screens. First use is the FindMySpot school presentation on 2027-01-07; the tool itself is independent of FindMySpot.

- **Motivation:** Figma Slides and Keynote cannot embed live phone screens or custom, reusable timers in slides.
- **Core scenario:** On slide 02, two volunteers compete (Google Maps vs. FindMySpot). Both iPhones appear live in their frames, two timers measure the times. Slide 32 shows the same times as a recap.
- **Another live slide:** Slide 22, live demo with one iPhone.
- **Users:** Whoever is presenting (using a clicker, keyboard or trackpad); the audience is the class and the teacher.
- **Name:** Cuedeck, project files use the `.cuedeck` extension.

## Constraints and technology

The app runs on macOS 26 Tahoe, is written in Swift and SwiftUI, and needs neither internet nor external services.

- **Platform:** macOS 26, Swift, SwiftUI, Xcode. Document-based app: a project is a document you open, save and share.
- **iPhone picture:** iPhones via USB cable. The app reads the screen directly through AVFoundation and CoreMediaIO, like QuickTime. No QuickTime window, no cropping, no sharing prompt. On presentation day one iPhone via USB, the other via AirPlay over a dedicated hotspot, see "iPhone sources". (As of 2026-12-19: see decisions in the README, AirPlay is questionable.)
- **Slides:** 33 SVG files from Figma, 1920 × 1080. Placeholders on slides 02, 22 and 32 are hidden in the export. How the app renders SVG (native or via a library) is checked in a prototype first. (Decided: WebKit.)
- **Screens:** The projector shows the presentation full screen, the laptop shows the presenter view. Assignment is automatic and can be swapped with a button.
- **Controls:** Presenter clicker, keyboard and mouse/trackpad. Key bindings are freely configurable (F19). Whoever is speaking operates the laptop.
- **Fonts:** Geist and Geist Mono are bundled with the app so blocks look like the slides. (Decided for now: system font.)
- **Deadline:** finished and tested by 2027-01-06.

## Functional requirements

19 of 24 requirements are Must; without them the race on slide 02 and the recap on slide 32 do not work. Should and Could only if time permits.

| ID | Area | Requirement | Priority | Acceptance criterion |
| --- | --- | --- | --- | --- |
| F1 | Slides | Import SVG slides: pick multiple files or a folder, order by file name | Must | 33 SVGs appear in the right order and sharp on the projector |
| F2 | Slides | Replace individual slides, keeping notes and blocks | Should | After replacing a slide, notes and blocks are still in the same place |
| F3 | Slides | New blank slides with a background color; duplicate, reorder, delete, hide slides | Must | A hidden slide is skipped while presenting; each change is one undo step |
| F4 | Navigation | Next and previous via clicker, arrow keys, Page Up/Page Down, space bar and mouse click; number + Enter jumps directly | Must | "22" + Enter shows slide 22 |
| F5 | Navigation | Cross-fade between slides, adjustable duration, default 300 ms; blocks fade along | Must | No hard cut; a live picture keeps running during the fade |
| F6 | Display | Full-screen presentation on the projector, 16:9 letterboxed for other formats, mouse cursor hidden | Must | Slide fills the projector without distortion |
| F7 | Display | Two modes: edit and present | Must | While presenting, blocks are locked and editing controls are invisible |
| F8 | Presenter view | On the laptop: current and next slide including blocks, notes, clock, elapsed time, slide counter | Must | Navigating on the laptop moves the projector immediately |
| F9 | Presenter view | Enter and edit speaker notes per slide | Must | Note appears in the presenter view and persists after saving |
| F10 | Blocks | Drag blocks from a palette onto a slide, move, resize, duplicate, delete | Must | Position and size are exactly the same after reopening the file |
| F11 | Blocks | Inspector: set properties of the selected block (font, size, color, alignment, keys, group, source) | Must | Every setting takes effect immediately and is saved |
| F12 | Timer | Timer block as a stopwatch without limit, displayed as m:ss | Must | Counts up until its stop key is pressed |
| F13 | Timer | Timer groups: every timer belongs to a group; a group's start key starts all its timers; each timer has its own stop key; reset per group | Must | Group "race": one key starts both timers, keys 1 and 2 stop them individually |
| F14 | Timer | More timer modes (countdown, limit) can be added later | Could | A new mode needs no rework of existing timers |
| F15 | Timer | Timer result block: shows the stopped time of a chosen timer on another slide, "?:??" before that | Must | Slide 32 shows the times from slide 02 |
| F16 | Timer | Save results immediately when stopped; "Reset results" | Must | After a crash and restart the times are still there |
| F17 | Screen | Screen block shows an iPhone live, via USB or as a window (ScreenCaptureKit); fill mode and corner radius adjustable | Must | iPhone picture fills the frame without borders, latency barely visible |
| F18 | Screen | Source slots: each slot has a primary and a fallback source (e.g. AirPlay window, then USB), switchable by key; the block connects automatically as soon as the iPhone is plugged in; several blocks can show the same source; "not connected" hint | Must | Plugging in and out needs no interaction in the app |
| F19 | Settings | Freely configurable key bindings: every action (next, previous, start group, stop timer, reset, …) gets any number of keys; stored locally, exportable and importable | Must | A clicker key can be assigned to an action via "press key"; exported settings work on another Mac |
| F20 | File | Project as a single file with its own extension, containing everything: slides, notes, blocks, timers, results | Must | File copied to another Mac and opened: everything is there |
| F21 | File | Autosave | Must | After a crash at most the last change is missing |
| F22 | Extensibility | Everything on a slide is an encapsulated block behind one interface ([BLOCKS.md](BLOCKS.md)), so users may write their own later | Must | A new type only needs its own folder and a registry entry; no shared code asks for a type |
| F23 | Navigation | Slide overview grid for quick jumping | Could | Clicking a thumbnail opens that slide |
| F24 | Animation | Steps per slide for any block: appear, disappear, change, emphasize; on click, with or after the step before; texts line by line | Must | "Next" runs the steps before it changes the slide; "back" goes back one step |
| F25 | Transitions | Per slide: none, cross-fade, push, cover, wipe or magic move, with direction, duration and curve; optionally going on by itself | Must | Blocks on both slides move to their new place while live pictures go on; a key press during a transition shows the new slide and skips nothing |

## Non-functional requirements

| ID | Area | Requirement |
| --- | --- | --- |
| N1 | Offline | Runs without internet; slides and notes live in the project file, fonts in the app |
| N2 | Platform | macOS 26 Tahoe on Apple silicon; other systems not needed |
| N3 | Latency | iPhone picture at most about 150 ms behind the real phone |
| N4 | Image quality | Slides as vectors, sharp at any projector resolution; iPhone picture at 30 fps or more |
| N5 | Reliability | A disconnected iPhone or an error in a block does not stop the presentation |
| N6 | Startup | From double-clicking the file to the first slide in under 5 seconds; iPhones connect without interaction |
| N7 | Controls | All live actions (slide changes, timers) via keyboard or clicker, without a mouse |
| N8 | Smoothness | Fades and live pictures without visible stutter, even with two iPhones |
| N9 | Maintainability | Blocks as separate modules; state centralized in the document model |
| N10 | Privacy | No data leaves the Mac; the app only asks for camera/device access for the iPhones |

## Project file and data model

A project is a single file with its own extension, technically a ZIP archive. It contains everything about the project: the slides with notes and blocks, the pictures, timers and results. Key bindings are not part of the project but of the app settings on each Mac; they can be exported and imported separately. A ZIP stays a single file when sent via Teams or mail, whereas a macOS package would arrive as a folder.

```text
VA-Presentation.cuedeck       (ZIP with its own extension)
├── presentation.json         slide order, settings, timers, groups, sources
├── results.json              timer results
├── slides/<id>.json          one file per slide: notes, elements, animations
└── media/<hash>.svg …        pictures, each stored once

Settings (local, exportable separately)
└── settings.json             key bindings, fade duration, screen assignment
```

Positions and sizes are percentages of the slide (1920 × 1080), so they match on every screen. [FILE-FORMAT.md](FILE-FORMAT.md) describes the current format. The example below shows the values as
planned at first, when everything was in one `project.json`.

```json
{
  "version": 1,
  "settings": { "fadeMs": 300, "presentationScreen": "auto" },
  "slides": [
    { "id": "s02", "file": "slides/02.svg", "notes": "Bring two volunteers to the front …",
      "blocks": [
        { "id": "b1", "type": "screen", "source": "phoneA", "x": 17.2, "y": 17.6, "w": 19.8, "h": 72.2,
          "fill": "fit", "radius": 54 },
        { "id": "b2", "type": "timer", "timer": "googleMaps", "x": 39.6, "y": 40.0, "w": 20.8, "h": 11.1,
          "style": { "font": "Geist Mono", "size": 120, "color": "#C7ED16", "align": "center" } }
      ] },
    { "id": "s32", "file": "slides/32.svg", "notes": "",
      "blocks": [ { "id": "b9", "type": "timerResult", "timer": "googleMaps", "placeholder": "?:??",
                    "x": 5.4, "y": 35.2, "w": 30, "h": 22 } ] }
  ],
  "timerGroups": { "race": { "startKey": "S", "resetKey": "R" } },
  "timers": {
    "googleMaps": { "label": "Google Maps", "group": "race", "mode": "stopwatch", "stopKey": "1" },
    "findMySpot": { "label": "FindMySpot", "group": "race", "mode": "stopwatch", "stopKey": "2" }
  },
  "sources": {
    "phoneA": { "label": "iPhone Google Maps",
                "sources": [ { "type": "window", "match": "AirPlay" },
                              { "type": "usb", "deviceId": "…" } ] },
    "phoneB": { "label": "iPhone FindMySpot",
                "sources": [ { "type": "usb", "deviceId": "…" } ] }
  },
  "results": { "googleMaps": null, "findMySpot": null }
}
```

| What | Saved | Reason |
| --- | --- | --- |
| Slides, notes, blocks, settings | Yes, in the project file | Core data |
| Timer results | Yes, immediately when stopped | Must be there on slide 32 even after a restart |
| Running timer | No | Only relevant during the race |
| iPhone connection | Only the device assignment | The picture itself is live; the app reconnects when plugged in |

The values in the example are placeholders. The real positions of the phone frames are read from Figma before implementation.

## iPhone sources

On presentation day one iPhone runs via USB and the other via AirPlay over a dedicated hotspot; if AirPlay fails, both come via USB. In code, sources are interchangeable so a custom network stream can be added later without rework. (As of 2026-12-19: see README, section Decisions.)

| Source type | Technology | Use |
| --- | --- | --- |
| iPhone via USB | AVFoundation with CoreMediaIO screen capture enabled | FindMySpot iPhone; fallback for both |
| Window | ScreenCaptureKit captures the window of the macOS AirPlay receiver | Google Maps iPhone over the hotspot |
| Custom network stream (later) | iPhone app with ReplayKit sends, Cuedeck receives | After the presentation, as another source type |

Reasons for the mix:

- Two iPhones via USB are often unreliable according to user reports ([OBS forum](https://obsproject.com/forum/threads/2-iphones.95800/), [OBS forum](https://obsproject.com/forum/threads/2-ios-screens-in-obs-at-same-time-not-as-webcams.126428/)).
- The built-in AirPlay receiver usually shows only one device at a time ([Reflector, vendor](https://www.airsquirrels.com/reflector/resources/everything-you-need-to-know-about-screen-mirroring-iphone-ios-ipad-ipados)).
- A dedicated hotspot avoids locked-down school Wi-Fi. Managed company Macs may lack the AirPlay receiver ([Apple Support](https://support.apple.com/en-euro/guide/mac-help/mchleee00ec8/12.0/mac)).

Code structure: every source conforms to the same protocol. A screen block shows a source slot, and the slot knows an ordered list of sources (primary and fallback).

```swift
protocol VideoSource: AnyObject {
    var id: String { get }
    var displayName: String { get }
    var state: SourceState { get }           // connected, connecting, disconnected
    var layer: CALayer { get }               // picture for the block
    func start() async throws
    func stop()
}

// Today: USBDeviceSource, WindowCaptureSource
// Later: NetworkStreamSource (custom ReplayKit app)
```

Setup:

1. Set up a hotspot (e.g. an iPhone as hotspot); the Mac and the AirPlay iPhone join it. Set the AirPlay receiver on the Mac to "Anyone on the same network".
2. Connect the USB iPhone directly to a USB-C port on the Mac, no hub.
3. Before 2027-01-06, test once in the classroom with both iPhones, including switching to the fallback source.

## Out of scope

As of the analysis, the app plays finished slides and does not edit them. On 2027-01-01 Josia decided that Cuedeck should
become a full presentation app with its own slides and animations. Designing slides with text, shapes, lines and images is built on
the Mac (F3, F10, F11, F22), and so are animations of single blocks (F24) and transitions between slides (F25). Not planned at first:

- Windows, Linux, web or iPad; Janik and Ben rehearse with the deck in Figma Slides
- Backup videos in the tool
- Analysis or list of race results; results only appear on slide 32
- Remote control via phone, cloud storage, simultaneous editing by several people
- Recording or exporting the presentation as video

## Open questions (as of the analysis)

- [ ] Test the mixed setup (USB + AirPlay over hotspot) in the classroom before 2027-01-06
- [ ] Define default key bindings: which keys does the clicker send?
- [x] SVG rendering: native or via a library, checked in a prototype, decided: WebKit (see README)
