# Cuedeck – Anforderungsanalyse

Stand: 19.12.2026 · Autorin: Josia Schweizer · Quelle: Claude Doc https://claude.ai/artifact/NEJgPqfKPsdQyayAgUFriR (vollständig übernommen)

## Ziel und Kontext

Cuedeck ist eine native macOS-App für Präsentationen mit Live-Inhalten. Sie spielt SVG-Folien ab und legt Live-Bausteine darüber: Timer, Timer-Ergebnisse und Live-Bildschirme von iPhones. Erster Einsatz ist die VA-Präsentation von FindMySpot am 07.01.2027; das Tool selbst ist von FindMySpot unabhängig.

- **Anlass:** Figma Slides und Keynote können keine Live-Handybildschirme und keine eigenen, wiederverwendbaren Timer in Folien einbetten.
- **Kernszenario:** Auf Folie 02 treten zwei Freiwillige gegeneinander an (Google Maps vs. FindMySpot). Beide iPhones erscheinen live in den Rahmen, zwei Timer messen die Zeiten. Folie 32 zeigt dieselben Zeiten als Rückblende.
- **Weitere Live-Folie:** Folie 22, Live-Demo mit einem iPhone.
- **Nutzer:** Wer präsentiert (bedient per Clicker, Tastatur oder Trackpad); Publikum sind Klasse und Lehrperson.
- **Name:** Cuedeck, Projektdateien mit der Endung .cuedeck.

## Rahmenbedingungen und Technik

Die App läuft auf macOS 26 Tahoe, ist in Swift und SwiftUI geschrieben und braucht weder Internet noch externe Dienste.

- **Plattform:** macOS 26, Swift, SwiftUI, Xcode. Dokumentbasierte App: ein Projekt ist ein Dokument, das man öffnet, speichert und weitergibt.
- **iPhone-Bild:** iPhones per USB-Kabel. Die App liest den Bildschirm direkt über AVFoundation und CoreMediaIO, so wie QuickTime. Kein QuickTime-Fenster, kein Zuschneiden, keine Freigabe-Abfrage. Am Präsentationstag ein iPhone per USB, das andere per AirPlay über einen eigenen Hotspot, siehe «iPhone-Quellen». (Stand 19.12.: siehe Entscheidungen im README, AirPlay ist fraglich.)
- **Folien:** 33 SVG-Dateien aus Figma, 1920 × 1080. Platzhalter auf Folie 02, 22 und 32 sind im Export ausgeblendet. Wie die App SVG darstellt (systemeigen oder per Bibliothek), ebenfalls zuerst im Prototyp prüfen. (Entschieden: WebKit.)
- **Bildschirme:** Beamer zeigt die Präsentation im Vollbild, der Laptop die Referentenansicht. Zuordnung automatisch, per Knopf vertauschbar.
- **Bedienung:** Presenter-Clicker, Tastatur und Maus/Trackpad. Die Tastenbelegung ist frei konfigurierbar (F19). Den Laptop bedient jeweils, wer gerade spricht.
- **Schriften:** Geist und Geist Mono sind in der App enthalten, damit Bausteine wie die Folien aussehen. (Vorerst entschieden: Systemschrift.)
- **Termin:** fertig und getestet bis 06.01.2027.

## Funktionale Anforderungen

18 von 23 Anforderungen sind Muss; ohne sie funktionieren das Rennen auf Folie 02 und die Rückblende auf Folie 32 nicht. Soll und Kann kommen nur, wenn Zeit bleibt.

| ID | Bereich | Anforderung | Priorität | Akzeptanzkriterium |
| --- | --- | --- | --- | --- |
| F1 | Folien | SVG-Folien importieren: mehrere Dateien oder Ordner wählen, Reihenfolge nach Dateiname | Muss | 33 SVGs erscheinen in der richtigen Reihenfolge und scharf auf dem Beamer |
| F2 | Folien | Einzelne Folien ersetzen, Notizen und Bausteine bleiben | Soll | Nach dem Ersetzen einer Folie stehen Notizen und Bausteine noch am gleichen Ort |
| F3 | Folien | Folien umsortieren, löschen, ausblenden | Kann | Ausgeblendete Folie wird beim Präsentieren übersprungen |
| F4 | Navigation | Weiter und zurück per Clicker, Pfeiltasten, PageUp/PageDown, Leertaste und Mausklick; Nummer + Enter springt direkt | Muss | «22» + Enter zeigt Folie 22 |
| F5 | Navigation | Überblendung (Fade) zwischen Folien, Dauer einstellbar, Standard 300 ms; Bausteine blenden mit | Muss | Kein harter Sprung; ein Live-Bild läuft während der Überblendung weiter |
| F6 | Anzeige | Präsentation im Vollbild auf dem Beamer, 16:9 mit Rand bei anderem Format, Mauszeiger ausgeblendet | Muss | Folie füllt den Beamer ohne Verzerrung |
| F7 | Anzeige | Zwei Modi: Bearbeiten und Präsentieren | Muss | Beim Präsentieren sind Bausteine fixiert und Bearbeitungselemente unsichtbar |
| F8 | Referentenansicht | Auf dem Laptop: aktuelle und nächste Folie samt Bausteinen, Notizen, Uhrzeit, verstrichene Zeit, Folienzähler | Muss | Blättern auf dem Laptop bewegt den Beamer sofort mit |
| F9 | Referentenansicht | Sprechernotizen pro Folie erfassen und bearbeiten | Muss | Notiz erscheint in der Referentenansicht und bleibt nach dem Speichern erhalten |
| F10 | Bausteine | Bausteine aus einer Palette auf eine Folie ziehen, verschieben, Grösse ändern, duplizieren, löschen | Muss | Position und Grösse sind nach dem Öffnen der Datei exakt gleich |
| F11 | Bausteine | Inspektor: Eigenschaften des gewählten Bausteins einstellen (Schrift, Grösse, Farbe, Ausrichtung, Tasten, Gruppe, Quelle) | Muss | Jede Einstellung wirkt sofort und wird gespeichert |
| F12 | Timer | Timer-Baustein als Stoppuhr ohne Limit, Anzeige m:ss | Muss | Läuft hoch, bis seine Stopp-Taste gedrückt wird |
| F13 | Timer | Timer-Gruppen: jeder Timer gehört zu einer Gruppe; die Start-Taste einer Gruppe startet alle ihre Timer; jeder Timer hat eine eigene Stopp-Taste; Reset pro Gruppe | Muss | Gruppe «Rennen»: eine Taste startet beide Timer, Taste 1 und 2 stoppen sie einzeln |
| F14 | Timer | Weitere Timer-Modi (Countdown, Limit) später ergänzbar | Kann | Neuer Modus braucht keinen Umbau bestehender Timer |
| F15 | Timer | Timer-Ergebnis-Baustein: zeigt die gestoppte Zeit eines gewählten Timers auf einer anderen Folie, davor «?:??» | Muss | Folie 32 zeigt die Zeiten von Folie 02 |
| F16 | Timer | Ergebnisse sofort beim Stoppen sichern; «Ergebnisse zurücksetzen» | Muss | Nach einem Absturz und Neustart sind die Zeiten noch da |
| F17 | Bildschirm | Bildschirm-Baustein zeigt ein iPhone live, per USB oder als Fenster (ScreenCaptureKit); Füllmodus und Eckenradius einstellbar | Muss | iPhone-Bild füllt den Rahmen ohne Ränder, Verzögerung kaum sichtbar |
| F18 | Bildschirm | Quellen-Slots: jeder Slot hat eine Haupt- und eine Ersatzquelle (z. B. AirPlay-Fenster, dann USB), umschaltbar per Taste; Baustein verbindet sich automatisch, sobald das iPhone eingesteckt ist; mehrere Bausteine können dieselbe Quelle zeigen; Hinweis «nicht verbunden» | Muss | Ein- und Ausstecken braucht keine Bedienung in der App |
| F19 | Einstellungen | Tastenbelegung frei konfigurierbar: jede Aktion (weiter, zurück, Gruppe starten, Timer stoppen, Reset, …) bekommt beliebig viele Tasten; lokal gespeichert, export- und importierbar | Muss | Eine Clicker-Taste lässt sich per «Taste drücken» einer Aktion zuordnen; exportierte Einstellungen funktionieren auf einem anderen Mac |
| F20 | Datei | Projekt als eine einzige Datei mit eigener Endung, alles enthalten: Folien, Notizen, Bausteine, Timer, Ergebnisse | Muss | Datei auf einen anderen Mac kopiert, geöffnet: alles ist da |
| F21 | Datei | Automatisch speichern | Muss | Nach einem Absturz fehlt höchstens die letzte Änderung |
| F22 | Erweiterbarkeit | Neue Bausteintypen ohne Umbau ergänzen (Baustein-Registry) | Soll | Ein neuer Typ braucht nur eine neue Datei und einen Eintrag in der Registry |
| F23 | Navigation | Folienübersicht als Raster zum schnellen Springen | Kann | Klick auf eine Miniatur öffnet diese Folie |

## Nicht-funktionale Anforderungen

| ID | Bereich | Anforderung |
| --- | --- | --- |
| N1 | Offline | Läuft ohne Internet; Folien und Notizen liegen in der Projektdatei, Schriften in der App |
| N2 | Plattform | macOS 26 Tahoe auf Apple Silicon; andere Systeme nicht nötig |
| N3 | Verzögerung | iPhone-Bild höchstens ca. 150 ms hinter dem echten Handy |
| N4 | Bildqualität | Folien als Vektor, auf jeder Beamer-Auflösung scharf; iPhone-Bild mit 30 fps oder mehr |
| N5 | Zuverlässigkeit | Abbruch eines iPhones oder ein Fehler in einem Baustein stoppt die Präsentation nicht |
| N6 | Start | Von Doppelklick auf die Datei bis zur ersten Folie unter 5 Sekunden; iPhones ohne Bedienung verbunden |
| N7 | Bedienung | Alle Live-Aktionen (Folienwechsel, Timer) per Tastatur oder Clicker, ohne Maus |
| N8 | Flüssigkeit | Überblendung und Live-Bilder ohne sichtbares Ruckeln, auch mit zwei iPhones |
| N9 | Wartbarkeit | Bausteine als eigene Module; Zustand zentral im Dokumentmodell |
| N10 | Datenschutz | Keine Daten verlassen den Mac; die App fragt nur nach Kamera-/Gerätezugriff für die iPhones |

## Projektdatei und Datenmodell

Ein Projekt ist eine einzige Datei mit eigener Endung, technisch ein ZIP-Archiv. Darin liegt alles zum Projekt: die Folien und eine JSON-Datei mit Notizen, Bausteinen, Timern und Ergebnissen. Die Tastenbelegung gehört nicht zum Projekt, sondern zu den App-Einstellungen auf dem jeweiligen Mac; sie lässt sich separat exportieren und importieren. Ein ZIP bleibt auch beim Versand per Teams oder Mail eine Datei, ein macOS-Paket würde dort als Ordner ankommen.

```text
VA-Praesentation.cuedeck      (ZIP mit eigener Endung)
├── project.json              Notizen, Bausteine, Timer, Ergebnisse, Folien-Einstellungen
└── slides/01.svg … 33.svg    Folien aus Figma

Einstellungen (lokal, separat exportierbar)
└── settings.json             Tastenbelegung, Überblendungsdauer, Bildschirmzuordnung
```

Positionen und Grössen stehen in Prozent der Folie (1920 × 1080), damit sie auf jedem Bildschirm stimmen.

```json
{
  "version": 1,
  "settings": { "fadeMs": 300, "presentationScreen": "auto" },
  "slides": [
    { "id": "s02", "file": "slides/02.svg", "notes": "Zwei Freiwillige nach vorne holen …",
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
  "timerGroups": { "rennen": { "startKey": "S", "resetKey": "R" } },
  "timers": {
    "googleMaps": { "label": "Google Maps", "group": "rennen", "mode": "stopwatch", "stopKey": "1" },
    "findMySpot": { "label": "FindMySpot", "group": "rennen", "mode": "stopwatch", "stopKey": "2" }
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

| Was | Gespeichert | Grund |
| --- | --- | --- |
| Folien, Notizen, Bausteine, Einstellungen | Ja, in der Projektdatei | Kerndaten |
| Timer-Ergebnisse | Ja, sofort beim Stoppen | Müssen auf Folie 32 auch nach einem Neustart da sein |
| Laufender Timer | Nein | Nur während des Rennens relevant |
| iPhone-Verbindung | Nur die Gerätezuordnung | Das Bild selbst kommt live; beim Einstecken verbindet die App neu |

Die Werte im Beispiel sind Platzhalter. Die echten Positionen der Handyrahmen lesen wir vor dem Programmieren aus Figma aus.

## iPhone-Quellen

Am Präsentationstag läuft ein iPhone per USB und das andere per AirPlay über einen eigenen Hotspot; fällt AirPlay aus, kommen beide per USB. Im Code sind Quellen austauschbar, damit später ein eigener Netzwerk-Stream ohne Umbau dazukommen kann. (Stand 19.12.: siehe README, Abschnitt Entscheidungen.)

| Quelltyp | Technik | Einsatz |
| --- | --- | --- |
| iPhone per USB | AVFoundation mit CoreMediaIO-Freigabe | FindMySpot-iPhone; Ersatzquelle für beide |
| Fenster | ScreenCaptureKit nimmt das Fenster des macOS-AirPlay-Empfängers auf | Google-Maps-iPhone über den Hotspot |
| Eigener Netzwerk-Stream (später) | iPhone-App mit ReplayKit sendet, Cuedeck empfängt | Nach der VA, als weiterer Quelltyp |

Gründe für die Mischung:

- Zwei iPhones per USB laufen laut Erfahrungsberichten oft unzuverlässig ([OBS-Forum](https://obsproject.com/forum/threads/2-iphones.95800/), [OBS-Forum](https://obsproject.com/forum/threads/2-ios-screens-in-obs-at-same-time-not-as-webcams.126428/)).
- Der eingebaute AirPlay-Empfänger zeigt in der Regel nur ein Gerät gleichzeitig ([Reflector, Anbieter](https://www.airsquirrels.com/reflector/resources/everything-you-need-to-know-about-screen-mirroring-iphone-ios-ipad-ipados)).
- Ein eigener Hotspot umgeht gesperrte Schul-WLANs. Auf verwalteten Firmen-Macs kann der AirPlay-Empfänger fehlen ([Apple Support](https://support.apple.com/en-euro/guide/mac-help/mchleee00ec8/12.0/mac)).

Aufbau im Code: Jede Quelle erfüllt dasselbe Protokoll. Ein Bildschirm-Baustein zeigt einen Quellen-Slot, und der Slot kennt eine Reihenfolge von Quellen (Haupt- und Ersatzquelle).

```swift
protocol VideoSource: AnyObject {
    var id: String { get }
    var displayName: String { get }
    var state: SourceState { get }           // connected, connecting, disconnected
    var layer: CALayer { get }               // Bild für den Baustein
    func start() async throws
    func stop()
}

// Heute:  USBDeviceSource, WindowCaptureSource
// Später: NetworkStreamSource (eigene ReplayKit-App)
```

Vorgehen:

1. Hotspot einrichten (z. B. ein iPhone als Hotspot); Mac und AirPlay-iPhone verbinden sich damit. AirPlay-Empfänger auf dem Mac auf «Jeder im selben Netzwerk» stellen.
2. USB-iPhone direkt an einen USB-C-Port des Macs, kein Hub.
3. Vor dem 06.01. einmal im Schulzimmer mit beiden iPhones testen, inklusive Wechsel auf die Ersatzquelle.

## Abgrenzung

Die App spielt fertige Folien ab und bearbeitet sie nicht. Nicht vorgesehen sind:

- Folieninhalte oder Animationen in den Folien bearbeiten; das bleibt in Figma, die App macht nur die Überblendung zwischen Folien
- Windows, Linux, Web oder iPad; Janik und Ben üben mit dem Deck in Figma Slides
- Backup-Videos im Tool
- Auswertung oder Liste der Rennresultate; Ergebnisse erscheinen nur auf Folie 32
- Fernsteuerung per Handy, Cloud-Speicher, gleichzeitiges Bearbeiten durch mehrere Personen
- Aufnahme oder Export der Präsentation als Video

## Offene Fragen (Stand der Analyse)

- [ ] Gemischtes Setup (USB + AirPlay über Hotspot) vor dem 06.01. im Schulzimmer testen
- [ ] Standard-Tastenbelegung festlegen: welche Tasten sendet euer Clicker?
- [x] SVG-Darstellung: systemeigen oder per Bibliothek, im Prototyp prüfen, entschieden: WebKit (siehe README)
