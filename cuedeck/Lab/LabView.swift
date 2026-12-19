import ScreenCaptureKit
import SwiftUI
import UniformTypeIdentifiers

/// Throwaway prototypes for the three main risks: USB iPhone, AirPlay window capture and SVG rendering.
/// Menu Window > Prototyp-Labor (⇧⌘L).
struct LabView: View {
    var body: some View {
        TabView {
            USBLabView().tabItem { Text("iPhone per USB") }
            WindowLabView().tabItem { Text("Fenster (AirPlay)") }
            SVGLabView().tabItem { Text("SVG") }
        }
        .padding()
    }
}

// MARK: - iPhone via USB

struct USBLabView: View {
    @State private var source = USBDeviceSource()
    @State private var fill = true
    @State private var radius = 0.0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Picker("Gerät", selection: $source.preferredDeviceID) {
                    Text("Erstes iPhone").tag(String?.none)
                    ForEach(source.devices) { device in Text(device.name).tag(String?.some(device.id)) }
                }
                .frame(maxWidth: 320)
                Button("Verbinden") {
                    Task {
                        source.stop()
                        await source.start()
                    }
                }
                Toggle("Rahmen füllen", isOn: $fill)
                Text("Ecken")
                Slider(value: $radius, in: 0...80).frame(width: 140)
                Spacer()
                Label(
                    source.state.rawValue,
                    systemImage: source.state == .connected ? "dot.radiowaves.left.and.right" : "cable.connector.slash")
            }
            if !source.message.isEmpty {
                Text(source.message).foregroundStyle(.secondary)
            }
            HStack(spacing: 24) {
                // Like the phone frame on slide 02 (about 9 : 19.5).
                LayerView(layer: source.layer, cornerRadius: radius)
                    .aspectRatio(9.0 / 19.5, contentMode: .fit)
                    .overlay {
                        if source.state != .connected {
                            Text("nicht verbunden").foregroundStyle(.white)
                        }
                    }
                VStack(alignment: .leading, spacing: 8) {
                    Text("So testest du").font(.headline)
                    Text("1. iPhone per USB-C-Kabel direkt am Mac einstecken.")
                    Text("2. iPhone entsperren, «Diesem Computer vertrauen» bestätigen.")
                    Text("3. Nach ein paar Sekunden erscheint das Bild von selbst.")
                    Text(
                        "4. Verzögerung: Stoppuhr auf dem iPhone starten, iPhone und Mac zusammen filmen oder fotografieren."
                    )
                    Text("5. Aus- und wieder einstecken: Das Bild soll ohne Klick zurückkommen.")
                }
                .frame(maxWidth: 360, alignment: .leading)
            }
        }
        .task { await source.start() }
        .onChange(of: fill) { source.setFill(fill) }
        .onChange(of: source.preferredDeviceID) {
            Task {
                source.stop()
                await source.start()
            }
        }
    }
}

// MARK: - Window capture (AirPlay receiver)

struct WindowChoice: Identifiable, Hashable {
    let id: CGWindowID
    let label: String
}

struct WindowLabView: View {
    @State private var windows: [WindowChoice] = []
    @State private var selection: CGWindowID?
    @State private var source: WindowCaptureSource?
    @State private var fill = false
    @State private var error = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Picker("Fenster", selection: $selection) {
                    Text("–").tag(CGWindowID?.none)
                    ForEach(windows) { window in Text(window.label).tag(CGWindowID?.some(window.id)) }
                }
                .frame(maxWidth: 460)
                Button("Liste aktualisieren") { Task { await loadWindows() } }
                Toggle("Rahmen füllen", isOn: $fill)
                Spacer()
                Text(source?.state.rawValue ?? SourceState.disconnected.rawValue)
            }
            Text(
                "AirPlay-Empfänger in den Systemeinstellungen > Allgemein > AirDrop & Handoff einschalten, dann auf dem iPhone «Bildschirmsynchronisierung» mit diesem Mac wählen. Beim ersten Mal fragt macOS nach der Erlaubnis für Bildschirmaufnahme."
            )
            .font(.callout).foregroundStyle(.secondary)
            if !error.isEmpty { Text(error).foregroundStyle(.red) }
            if let message = source?.message, !message.isEmpty { Text(message).foregroundStyle(.red) }
            ZStack {
                Color.black
                if let source {
                    LayerView(layer: source.layer)
                } else {
                    Text("nicht verbunden").foregroundStyle(.white)
                }
            }
        }
        .task { await loadWindows() }
        .onChange(of: selection) { Task { await connect() } }
        .onChange(of: fill) { source?.setFill(fill) }
    }

    private func loadWindows() async {
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
            let own = Bundle.main.bundleIdentifier
            windows = content.windows
                .filter {
                    $0.frame.width > 100 && $0.frame.height > 100 && $0.owningApplication?.bundleIdentifier != own
                }
                .map { window in
                    WindowChoice(
                        id: window.windowID,
                        label: "\(window.owningApplication?.applicationName ?? "?") – \(window.title ?? "ohne Titel")")
                }
                .sorted { $0.label.localizedStandardCompare($1.label) == .orderedAscending }
            error = ""
            if selection == nil,
                let airplay = windows.first(where: { $0.label.localizedCaseInsensitiveContains("AirPlay") })
            {
                selection = airplay.id
            }
        } catch {
            self.error =
                "Keine Erlaubnis für Bildschirmaufnahme: Systemeinstellungen > Datenschutz & Sicherheit > Bildschirm- & Systemaudioaufnahme, Cuedeck erlauben und neu starten. (\(error.localizedDescription))"
        }
    }

    private func connect() async {
        source?.stop()
        guard let id = selection, let choice = windows.first(where: { $0.id == id }) else {
            source = nil
            return
        }
        let newSource = WindowCaptureSource(windowID: id, name: choice.label)
        newSource.setFill(fill)
        source = newSource
        await newSource.start()
    }
}

// MARK: - SVG

struct SVGLabView: View {
    @State private var data: Data?
    @State private var name = ""
    @State private var importing = false
    @State private var zoom = 1.0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button("SVG wählen …") { importing = true }
                Text(name).foregroundStyle(.secondary)
                Spacer()
                Text("Zoom")
                Slider(value: $zoom, in: 1...4).frame(width: 200)
                Text("\(zoom, specifier: "%.1f")×").monospacedDigit()
            }
            Text(
                "Beide Darstellungen nebeneinander. Mit Zoom 4× siehst du, ob Kanten und Schrift auf einem 4K-Beamer scharf bleiben."
            )
            .font(.callout).foregroundStyle(.secondary)
            HStack(alignment: .top, spacing: 16) {
                ForEach(SlideRenderer.allCases) { renderer in
                    VStack(alignment: .leading) {
                        Text(renderer.rawValue).font(.headline)
                        ScrollView([.horizontal, .vertical]) {
                            SlideView(data: data, renderer: renderer)
                                .frame(width: 480 * zoom, height: 270 * zoom)
                        }
                    }
                }
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.svg]) { result in
            guard case .success(let url) = result else { return }
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            data = try? Data(contentsOf: url)
            name = url.lastPathComponent
        }
    }
}
