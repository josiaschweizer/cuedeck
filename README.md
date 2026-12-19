# Cuedeck

Native macOS-App (Swift, SwiftUI) für Präsentationen mit Live-Inhalten: SVG-Folien aus Figma plus Live-Bausteine (Timer, Timer-Ergebnisse, Live-Bild von iPhones). Erster Einsatz: VA-Präsentation von FindMySpot am **07.01.2027**. Fertig und getestet bis **06.01.2027**.

Weitere Dokumente:

- [docs/ANFORDERUNGEN.md](docs/ANFORDERUNGEN.md) – vollständige Anforderungsanalyse (F1–F23, N1–N10, Datenmodell, iPhone-Quellen, Abgrenzung)
- [docs/UMSETZUNGSPLAN.md](docs/UMSETZUNGSPLAN.md) – Phasen, Zeitplan, Risiken, offene Punkte mit Status
- Online-Originale (Claude Docs): Anforderungsanalyse https://claude.ai/artifact/NEJgPqfKPsdQyayAgUFriR · Umsetzungsplan https://claude.ai/artifact/PKWYLGHuTjvNFNS751JVLG

## Stand (19.12.2026)

| Phase | Status |
| --- | --- |
| 0 · Risiko-Prototypen (USB, AirPlay-Fenster, SVG) | erledigt und getestet |
| 1 · Dokument und Datei (.cuedeck, Import, Notizen, Autosave) | erledigt |
| 2 · Präsentieren (Beamer, Referentenansicht, Navigation, Fade) | erledigt, Performance-Fixes eingebaut, Test durch Josia läuft |
| 3 · Timer und Live-Bild auf der Folie | **als Nächstes** |
| 4 · Editor (Palette, Inspektor) und Tastenbelegung (F19) | offen |
| 5 · Echtes Deck (Positionen aus Figma, Folien 02/22/32) | offen |
| 6 · Generalprobe im Schulzimmer (05.–06.01.) | offen |

### Was schon funktioniert

- Document App mit eigenem Dateityp `.cuedeck` (Typ-ID `ch.josia.cuedeck.project`, MIME `application/x-cuedeck`). Speichern mit ⌘S, danach Autosave. Finder erkennt «Cuedeck-Projekt».
- Folien importieren: mehrere SVGs oder ein Ordner, Reihenfolge nach Dateiname. Folienliste mit Vorschau links, Folie rechts, Notizfeld pro Folie darunter.
- Präsentieren mit ⌘↩ (Toolbar oder Menü «Präsentation»), ab aktueller Folie.
- Beamer: randloses Vollbild auf dem zweiten Bildschirm (sonst Hauptbildschirm), schwarz, 16:9 eingepasst, Mauszeiger aus, Überblendung (Standard 300 ms aus `settings.fadeMs`).
- Referentenansicht: aktuelle Folie gross, nächste klein, Notizen, Uhrzeit, verstrichene Zeit, Zähler «12 / 33», Bildschirme tauschen.
- Bildschirm an-/abstecken: Fenster werden automatisch neu angeordnet.
- Ausgeblendete Folien werden beim Präsentieren übersprungen (Knopf zum Ausblenden im Editor fehlt noch).
- Prototyp-Labor (Menü Fenster, Prototyp-Labor, ⇧⌘L): iPhone per USB, Fenster-Aufnahme (AirPlay), SVG-Vergleich systemeigen vs. WebKit.
- Für Bausteine (Phase 3) ist eine leere Overlay-Ebene mit Positionen in Prozent vorbereitet.

### Tastenbelegung (Standard, zentral im KeyRouter, später konfigurierbar per F19)

| Aktion | Tasten |
| --- | --- |
| Weiter | → ↓ Bild↓ Leertaste, Linksklick auf den Beamer |
| Zurück | ← ↑ Bild↑, Rechtsklick |
| Springen | Nummer + ↩ (z. B. «22» + ↩); nach 2 s ohne Eingabe verworfen |
| Esc | verwirft eine eingetippte Nummer, sonst Präsentation beenden |
| B | Beamer ein-/ausblenden (bei zwei Bildschirmen: Beamer schwarz) |
| S | Bildschirme tauschen |

Im Editor blättern ← → (und ↑ ↓, Bild↑/↓, Leertaste), wenn der Folienbereich den Fokus hat; im Notizfeld blättern die Pfeiltasten nicht.

## Entscheidungen und Erkenntnisse

| Datum | Thema | Entscheidung / Erkenntnis |
| --- | --- | --- |
| 19.12. | iPhone per USB | Funktioniert problemlos (CoreMediaIO-Freigabe `kCMIOHardwarePropertyAllowScreenCaptureDevices` + AVCaptureSession, Gerät als `.external`/`.muxed`). Ein-/Ausstecken verbindet automatisch. |
| 19.12. | AirPlay | Der AirPlay-Empfänger von macOS öffnet die Spiegelung immer im Vollbild über den ganzen Mac. Für den Live-Einsatz problematisch (verdeckt Referentenansicht/Beamer). Code für Fenster-Aufnahme (ScreenCaptureKit) bleibt im Labor. Idee: Vollbild mit ⌃⌘F verlassen und prüfen, ob Aufnahme auch hinter anderen Fenstern geht – nur falls nötig. |
| 19.12. | Zwei iPhones | Josia hat aktuell nur ein iPhone. **Offen:** Test mit zwei iPhones gleichzeitig per USB (direkt am Mac, kein Hub). Wenn stabil: AirPlay und Hotspot ganz streichen. Quellen bleiben im Code austauschbar (VideoSource-Protokoll). |
| 19.12. | SVG-Darstellung | **WebKit ist Standard.** Systemeigen (NSImage) rendert die Figma-Filter falsch (dunkler, blasser). Thumbnails in der Folienliste bleiben systemeigen (schnell). |
| 19.12. | Performance | Erst eine WKWebView pro Folie, dadurch 36 WebContent-Prozesse, Grafikprozess brach zusammen. Dann eine WebView pro Ansicht mit allen Folien. Danach Hänger 3–5 s pro «weiter»: Jede Figma-Folie hat einen Vollflächen-Schatten (feGaussianBlur über 1920 × 1080); WebKit braucht 90–220 ms pro Zeichnen in 4K, jedes Mal neu. **Lösung:** Jede Folie einmal im Hintergrund per WebKit in Beamer-Auflösung rendern (SlideImageCache), Beamer und Referentenansicht zeigen nur Bitmaps mit Core-Animation-Überblendung; nächste zwei und vorherige Folie vorbereitet; bei Bildschirmwechsel neu rendern. Editor nutzt weiterhin eine WebView (ca. 0,2 s pro Wechsel normal). |
| 19.12. | ZIP | Eigener ZIP-Code (`Document/ZipArchive.swift`, Deflate über Apples Compression-Framework, CRC32 selbst) statt ZIPFoundation. Getestet: `unzip -t` ok; liest Archive von `zip -r`, `zip -D`, `ditto -c -k`; byte-gleich. |
| 19.12. | Dateiformat | ZIP statt macOS-Paket, damit es beim Versand per Teams/Mail eine Datei bleibt. Typ konform zu `public.data`/`public.content`. |
| 19.12. | Schrift | Vorerst Systemschrift statt Geist / Geist Mono. Die Folien-SVGs enthalten Text als Pfade, dort spielt die Schrift keine Rolle; betrifft nur Bausteine (Timer). |
| 19.12. | Tasten | Pfeiltasten als Standardbelegung; Clicker mit Bild↑/↓ funktionieren damit. Welche Tasten der echte Clicker sendet: offen. |
| 19.12. | Versionskontrolle | Josia macht Git selbst. Claude führt keine git-Befehle aus. |
| 19.12. | App-Icon | Entstand separat: dunkle Variante mit Glas-Look («Folie und iPhone», ruhig, Milchglas), Farben `#03201C` / `#C7ED16`, in allen 10 Grössen im AppIcon-Set. Ein eigenes Dokument-Icon für `.cuedeck` fehlt noch. |

## Code-Struktur

Alles unter `cuedeck/` gehört automatisch zum App-Target.

**App/**
- `CuedeckApp.swift` – Einstiegspunkt: `DocumentGroup` für `.cuedeck`-Dokumente, Fenster «Prototyp-Labor» (⇧⌘L) und Menü «Präsentation» mit «Präsentieren» (⌘↩).

**Document/**
- `CuedeckDocument.swift` – `FileDocument` für `.cuedeck`: liest und schreibt das ZIP-Archiv (`project.json` plus `slides/*.svg`), definiert `UTType.cuedeck`.
- `ProjectModel.swift` – Datenmodell von `project.json` (Einstellungen, Folien mit Notizen/hidden/Bausteinen, Timer, Timer-Gruppen, Quellen-Slots, Ergebnisse); tolerant beim Lesen fehlender Felder.
- `ZipArchive.swift` – minimaler ZIP-Leser und -Schreiber ohne Fremdbibliothek (Deflate oder Stored, CRC32 selbst).

**Views/**
- `DocumentView.swift` – Hauptfenster: Folienliste mit Vorschaubildern, aktuelle Folie, Notizfeld, Blättern per Tastatur, Folien-Import, Start der Präsentation.

**Slides/**
- `SlideView.swift` – einzelne SVG-Folie in 16:9, wahlweise systemeigen (`NSImageView`) oder WebKit; enthält `SlideWebView` (WKWebView ohne Mausinteraktion und ohne weissen Hintergrund).
- `SlideStage.swift` – gemeinsame Folienbühne für Editor, Referentenansicht und Beamer: schwarz, 16:9, darüber die Bausteine-Ebene (`BlockOverlay`, Positionen in Prozent, Inhalt folgt in Phase 3).
- `DeckWebView.swift` – eine einzige WKWebView mit allen Folien übereinander, Wechsel per JavaScript; wird im Editor genutzt.

**Presentation/**
- `PresentationController.swift` – zentraler Zustand der Präsentation: aktuelle Folie, weiter/zurück (ausgeblendete überspringen), Sprung per Nummer + Enter, Startzeit, Fensterzustand.
- `KeyRouter.swift` – Tabelle der Tastenbelegung, ordnet Tastendrücke Aktionen zu (Grundlage für F19).
- `PresentationSession.swift` – öffnet und platziert Beamer- und Referenten-Fenster, leitet Tasten und Klicks weiter, reagiert auf Bildschirmwechsel, beendet die Präsentation.
- `BeamerView.swift` – Inhalt des Beamer-Fensters: Folie mit Überblendung, schwarz bei «B» mit zwei Bildschirmen.
- `PresenterView.swift` – Referentenansicht: aktuelle und nächste Folie, Zähler, Uhrzeit, verstrichene Zeit, Notizen, Knöpfe.
- `SlideImageCache.swift` – rendert Folien einmal per unsichtbarer WebView in Beamer-Auflösung zu Bitmaps, cacht die zuletzt gebrauchten und bereitet Nachbarn vor.
- `SlideBitmapView.swift` – zeigt Bitmaps aus dem Cache in einem CALayer, Wechsel per Core-Animation-Überblendung.

**Sources/**
- `VideoSource.swift` – gemeinsames Protokoll für alle Bildquellen (USB-iPhone, Fenster-Aufnahme, später weitere).
- `USBDeviceSource.swift` – iPhone-Bildschirm per USB-Kabel (CoreMediaIO-Freigabe plus AVFoundation), verbindet beim Ein-/Ausstecken automatisch.
- `WindowCaptureSource.swift` – nimmt ein Fenster per ScreenCaptureKit auf (z. B. den AirPlay-Empfänger).

**Lab/**
- `LabView.swift` – Prototyp-Labor aus Phase 0: iPhone per USB, Fenster-Aufnahme (AirPlay) und SVG-Vergleich systemeigen gegen WebKit.

**Assets.xcassets/** – App-Icon (`AppIcon.appiconset`) und Akzentfarbe.

Ausserhalb von `cuedeck/`: `Cuedeck-Info.plist` (Dokumenttyp-Deklarationen), `cuedeck.xcodeproj/`, `docs/` (Anforderungen und Plan), `1.svg` (erste Testfolie).

## Bauen und Starten

- In Xcode: `cuedeck.xcodeproj` öffnen, Scheme «cuedeck», «My Mac», ▶ bzw. ⌘R.
- Terminal: `xcode-select` zeigt auf diesem Mac auf die Command Line Tools. Entweder einmalig `sudo xcode-select -s /Applications/Xcode.app` ausführen oder so bauen:

  ```sh
  DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild \
    -project cuedeck.xcodeproj -scheme cuedeck -configuration Debug \
    -destination 'platform=macOS' -derivedDataPath /tmp/cuedeck-dd build
  ```

- Erster Start: macOS fragt nach Kamera (für USB-iPhone) und ggf. Bildschirmaufnahme (nur Fenster-Aufnahme/AirPlay; danach App neu starten).
- Die vielen Sandbox-Meldungen von WebContent in der Xcode-Konsole (pboard, launchservicesd, RunningBoard) sind normales WebKit-Rauschen und harmlos.
- `.cuedeck`-Dateien nicht in den Ordner `cuedeck/` legen (sonst landen sie in der App). Die Endung wird im Finder ausgeblendet, wenn im Sichern-Dialog «Erweiterung ausblenden» angehakt ist.

## Projekt-Einstellungen

Alles per Datei gesetzt, nichts muss in Xcode geklickt werden:

- `cuedeck.xcodeproj/project.xcproj` (neues Ordner-Format; alle Dateien unter `cuedeck/` gehören automatisch zum Target):
  - `PRODUCT_BUNDLE_IDENTIFIER = ch.josia.cuedeck`, `DEVELOPMENT_TEAM = 839PD39AWY`, automatisches Signing, `MACOSX_DEPLOYMENT_TARGET = 26.6`
  - `ENABLE_APP_SANDBOX`, `ENABLE_HARDENED_RUNTIME`
  - `ENABLE_USER_SELECTED_FILES = readwrite`
  - `ENABLE_RESOURCE_ACCESS_CAMERA = YES` (Entitlement `com.apple.security.device.camera`)
  - `ENABLE_OUTGOING_NETWORK_CONNECTIONS = YES` (WebKit bleibt in der Sandbox sonst oft leer; die App selbst nutzt kein Internet)
  - `INFOPLIST_FILE = Cuedeck-Info.plist` (wird mit der generierten Info.plist zusammengeführt)
  - `INFOPLIST_KEY_NSCameraUsageDescription`, `INFOPLIST_KEY_CFBundleDisplayName = Cuedeck`
  - `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, `SWIFT_APPROACHABLE_CONCURRENCY = YES`, Swift 5
- `Cuedeck-Info.plist` (liegt bewusst ausserhalb von `cuedeck/`): `CFBundleDocumentTypes` und `UTExportedTypeDeclarations` für `ch.josia.cuedeck.project` / Endung `cuedeck`. Muss mit `UTType.cuedeck` in `Document/CuedeckDocument.swift` übereinstimmen.

## Nächste Schritte

1. Josia testet den Präsentationsmodus nach dem Performance-Fix (zügig blättern, B, Referentenansicht).
2. **Phase 3:** Timer-Baustein (m:ss, Gruppen mit Start/Stopp/Reset), Ergebnis-Baustein («?:??», Ergebnisse sofort speichern, «Ergebnisse zurücksetzen»), Bildschirm-Baustein mit Quellen-Slot (USB-iPhone live auf der Folie, Füllmodus, Eckenradius, «nicht verbunden», Ersatzquelle). Bausteine zuerst direkt in `project.json`.
3. Phase 4: Editor (Palette, ziehen, Grösse, duplizieren, löschen, Inspektor), Einstellungsfenster für Tasten mit «Taste drücken», `settings.json` Export/Import, Knopf «Folie ausblenden».
4. Phase 5: alle 33 Folien importieren, Rahmen-Positionen aus Figma übernehmen, Bausteine auf 02, 22, 32.
5. Offen: zweites iPhone für den USB-Doppeltest, Clicker-Tasten, Generalprobe-Termin, Dokument-Icon, Test auf einem anderen Mac.
