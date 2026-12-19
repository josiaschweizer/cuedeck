# Cuedeck – Umsetzungsplan

Stand: 19.12.2026 · Quelle: Claude Doc https://claude.ai/artifact/PKWYLGHuTjvNFNS751JVLG (vollständig übernommen, Fortschritt ergänzt)

## Ausgangslage

Bis zum 06.01.2027 bleiben 18 Tage, davon etwa 4 Feiertage. Realistisch sind rund 12 Arbeitstage, also reicht es für die 18 Muss-Anforderungen, Soll und Kann fallen weg.

- **Xcode-Projekt:** `/Users/josiaschweizer/dev/cuedeck`, ursprünglich ein leeres SwiftUI-App-Template, inzwischen Document App.
- **Eingestellt:** Team 839PD39AWY mit automatischem Signing, Bundle-ID `ch.josia.cuedeck`, App Sandbox, Hardened Runtime, macOS 26.6 als Ziel, Swift 5 mit MainActor als Standard-Isolation.
- **Ordner-Format:** Das Projekt nutzt das neue Ordner-Format von Xcode (`project.xcproj`). Neue Swift-Dateien im Ordner `cuedeck/` sind automatisch Teil der App, ohne Klicken in Xcode.

## Vorgehen

Wir bauen zuerst das, was scheitern kann, und dann das Rennen auf Folie 02 von vorne bis hinten. Der Editor kommt zuletzt und so schlicht wie möglich.

1. **Risiken zuerst.** iPhone per USB, AirPlay-Fenster und SVG-Schärfe sind die drei Punkte, an denen das ganze Konzept hängt. Sie werden in den ersten zwei Tagen geklärt, bevor Zeit in Oberfläche fliesst.
2. **Präsentieren vor Bearbeiten.** Am 07.01. zählt der Beamer. Bausteine können anfangs direkt in `project.json` stehen; der Editor (F10, F11) macht das später bequem.
3. **Durchstich statt Schichten.** Nach jeder Phase läuft eine echte `.cuedeck`-Datei mit den echten 33 Folien. So merken wir Probleme früh und haben immer eine vorführbare Version.
4. **Ein Zustand, viele Ansichten.** Beamer, Referentenansicht und Editor lesen dasselbe Dokumentmodell. Blättern und Timer leben in einem zentralen Präsentations-Controller.
5. **Puffer einplanen.** 05.01. und 06.01. sind für den Test im Schulzimmer und Fehlerbehebung reserviert, nicht für neue Funktionen.
6. **Arbeitsteilung.** Claude schreibt den Code direkt im Ordner und baut mit `xcodebuild`, eine Phase nach der anderen. Josia testet mit iPhone und Beamer, gibt Rückmeldung und macht die Versionskontrolle (Git) selbst.

## Zeitplan

| Phase | Zeitraum | Inhalt | Status |
| --- | --- | --- | --- |
| 0 · Risiko-Prototypen | 19.–20.12. | USB, AirPlay-Fenster, SVG | erledigt 19.12. |
| 1 · Dokument und Datei | 21.–23.12. | Modell, ZIP, Import, Notizen | erledigt 19.12. |
| Weihnachtspause | 24.–26.12. | – | – |
| 2 · Präsentieren | 27.–28.12. | Beamer, Referentenansicht, Navigation, Fade | erledigt 19.12. (Test läuft) |
| 3 · Timer und Live-Bild | 29.–31.12. | Bausteine, Timer, Ergebnisse, Bildschirm-Baustein | offen, als Nächstes |
| 4 · Editor und Tasten | 02.–03.01. | Palette, Inspektor, Tastenbelegung | offen |
| 5 · Echtes Deck | 04.01. | Positionen aus Figma, Folie 02/22/32 | offen |
| 6 · Generalprobe, Fixes | 05.–06.01. | Schulzimmer-Test | offen |
| Fertig und getestet | 06.01.2027 | | |
| VA-Präsentation | 07.01.2027 | | |

Am 03.01. sollen alle 18 Muss-Anforderungen drin sein, danach kommt nichts Neues mehr.

## Phasen im Detail

1. **Risiko-Prototypen (19.–20.12.)** – erledigt
    - Projekt auf Document App umstellen, Dateityp `.cuedeck` (ZIP), Sandbox-Rechte, Kamera-Begründung.
    - iPhone per USB: CoreMediaIO-Freigabe, AVCaptureSession, Bild in einem Fenster. Verzögerung messen.
    - AirPlay-Fenster per ScreenCaptureKit aufnehmen.
    - SVG: eine echte Figma-Folie systemeigen rendern und gross skalieren; Plan B ist WebKit.
    - Abnahme: iPhone-Bild live mit 30 fps, kaum Verzögerung; Folie auf Beamer-Grösse scharf.
2. **Dokument und Datei (21.–23.12.)**, F1, F9 (Daten), F20, F21 – erledigt
    - Codable-Modell nach `project.json`, ZIP lesen und schreiben (eigener ZIP-Code, keine Fremdbibliothek), Autosave über das Dokumentsystem.
    - SVG-Ordner importieren, Reihenfolge nach Dateiname, Folienliste mit Vorschau.
    - Abnahme: 33 SVGs importiert, gespeichert, auf einem anderen Mac geöffnet, alles da. (Auf anderem Mac noch nicht getestet.)
3. **Präsentieren (27.–28.12.)**, F4–F8 – erledigt, Test durch Josia läuft
    - Beamer-Fenster im Vollbild auf dem zweiten Bildschirm, 16:9 mit Rand, Mauszeiger weg; Referentenansicht auf dem Laptop.
    - Weiter, zurück, Nummer + Enter, Überblendung 300 ms.
    - Zentrale Tastensteuerung mit Standardbelegung als Grundlage für F19.
    - Abnahme: Blättern auf dem Laptop bewegt den Beamer sofort mit.
4. **Timer und Live-Bild (29.–31.12.)**, F12, F13, F15–F18, N5 – offen
    - Bausteine auf Folien zeichnen (Positionen in Prozent), Timer-Gruppen mit Start, Stopp, Reset.
    - Ergebnisse sofort beim Stoppen speichern; Ergebnis-Baustein mit «?:??».
    - Bildschirm-Baustein mit Quellen-Slot, Haupt- und Ersatzquelle, automatischem Verbinden und «nicht verbunden».
    - Abnahme: Rennen auf Folie 02 und Rückblende auf Folie 32 laufen, Bausteine stehen noch direkt in `project.json`.
5. **Editor und Tasten (02.–03.01.)**, F9, F10, F11, F19 – offen
    - Palette, Bausteine ziehen, verschieben, Grösse ändern; Inspektor; Notizfeld pro Folie (Notizfeld schon vorhanden).
    - Einstellungsfenster mit «Taste drücken», `settings.json` exportieren und importieren.
6. **Echtes Deck (04.01.)**: Rahmen-Positionen aus Figma übernehmen, Bausteine auf Folie 02, 22, 32 setzen, Clicker-Tasten zuordnen.
7. **Generalprobe (05.–06.01.)**: im Schulzimmer mit Beamer, beiden iPhones (Hotspot nur falls AirPlay genutzt wird) und Wechsel auf die Ersatzquelle. Nur noch Fehler beheben.

Wird es knapp, wird zuerst der Editor schlanker: Bausteine per Zahlenfelder im Inspektor statt per Ziehen, Export und Import der Tasten zuletzt. Ausgeblendete Folien werden beim Präsentieren schon übersprungen; ein Knopf zum Ausblenden im Editor fehlt noch (F3, Kann).

## Risiken und Ausweichpläne

| Risiko | Woran wir es merken | Ausweichplan |
| --- | --- | --- |
| iPhone per USB erscheint nicht als Kamera oder ruckelt | Phase 0, Prototyp | Erledigt: USB läuft problemlos |
| Zwei iPhones gleichzeitig instabil | Test mit 2 Geräten (offen) und Generalprobe | Eines per USB, eines per AirPlay-Fenster; AirPlay öffnet aber Vollbild (siehe README) |
| SVG aus Figma wird falsch oder unscharf gerendert | Phase 0, echte Folie | Erledigt: WebKit rendert korrekt; systemeigen zu dunkel. Schlimmstenfalls PDF-Export aus Figma |
| Bildschirmaufnahme-Erlaubnis fehlt am Präsentationstag | Erster Start auf dem Präsentations-Mac | Erlaubnis bei der Generalprobe erteilen und App danach nicht neu signieren |
| Zeit reicht nicht | Phase 3 nicht bis 31.12. fertig | Editor schlank halten, Bausteine direkt in `project.json` pflegen |
| Absturz während der VA | Generalprobe | Ergebnisse sind sofort gespeichert; Neustart bis zur Folie unter 5 Sekunden (N6) |

## Was Josia beisteuert

- [x] Freigabe für Phase 0
- [x] Bauen: Claude baut selbst per `xcodebuild` auf dem Mac
- [x] Echte Folien als SVG (1.svg, später alle 33 im Download-Ordner)
- [x] Schriften: vorerst Systemschrift statt Geist
- [ ] Welche Tasten sendet der Clicker? (für die Standardbelegung; bisher Pfeiltasten, Bild↑/↓)
- [ ] Zweites iPhone für den Test mit zwei Geräten per USB besorgen
- [ ] Termin für die Generalprobe im Schulzimmer am 05. oder 06.01.
- [x] Git: macht Josia selbst
