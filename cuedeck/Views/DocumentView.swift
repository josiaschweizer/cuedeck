//
//  DocumentView.swift
//  cuedeck
//
//  Hauptfenster eines Projekts: Folienliste links, aktuelle Folie rechts mit Sprechernotizen.
//  Pfeiltasten (und Leertaste) blättern, solange der Folienbereich den Fokus hat.
//

import SwiftUI
import UniformTypeIdentifiers

struct DocumentView: View {
    @Binding var document: CuedeckDocument
    @Environment(\.openWindow) private var openWindow
    @State private var index = 0
    @State private var presentation: PresentationSession?
    @State private var windowID = UUID()
    @State private var importing = false
    @State private var importError = ""
    @FocusState private var canvasFocused: Bool

    private var slides: [Slide] { document.project.slides }
    private var currentSlide: Slide? { slides.indices.contains(index) ? slides[index] : nil }

    var body: some View {
        NavigationSplitView {
            List(selection: Binding<Int?>(
                get: { slides.indices.contains(index) ? index : nil },
                set: { if let v = $0 { index = v; canvasFocused = true } }
            )) {
                ForEach(Array(slides.enumerated()), id: \.offset) { i, slide in
                    HStack(spacing: 8) {
                        Text("\(i + 1)")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 22, alignment: .trailing)
                        // Vorschaubilder systemeigen: 33 WebViews in der Liste wären zu schwer.
                        SlideView(data: document.assets[slide.file], renderer: .native)
                            .frame(width: 112)
                    }
                    .tag(i)
                }
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 190)
        } detail: {
            VStack(spacing: 0) {
                ZStack {
                    Color(nsColor: .underPageBackgroundColor)
                    if let slide = currentSlide {
                        SlideStage(deck: slides.map { document.assets[$0.file] }, index: index,
                                   blocks: slide.blocks)
                            .padding(24)
                    } else {
                        ContentUnavailableView("Noch keine Folien", systemImage: "rectangle.stack",
                                               description: Text("SVG-Dateien oder einen Ordner über «Folien importieren» hinzufügen."))
                    }
                }
                .contentShape(Rectangle())
                .focusable()
                .focusEffectDisabled()
                .focused($canvasFocused)
                .onKeyPress(keys: [.leftArrow, .upArrow, .pageUp]) { _ in
                    step(-1)
                    return .handled
                }
                .onKeyPress(keys: [.rightArrow, .downArrow, .pageDown, .space]) { _ in
                    step(1)
                    return .handled
                }
                .onTapGesture { canvasFocused = true }

                Divider()
                notesEditor
                Divider()
                HStack {
                    Text(slides.isEmpty ? "Keine Folien" : "Folie \(index + 1) von \(slides.count)")
                        .monospacedDigit()
                    if !importError.isEmpty {
                        Text(importError).foregroundStyle(.red)
                    }
                    Spacer()
                    Text("← → blättern").foregroundStyle(.secondary)
                }
                .font(.callout)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
            }
        }
        .toolbar {
            ToolbarItemGroup {
                Button("Zurück", systemImage: "chevron.left") { step(-1) }
                    .disabled(index <= 0)
                Button("Weiter", systemImage: "chevron.right") { step(1) }
                    .disabled(index >= slides.count - 1)
                Button("Präsentieren", systemImage: "play.rectangle.fill") { startPresentation() }
                    .help("Präsentation ab aktueller Folie starten (⌘↩)")
                    .disabled(slides.isEmpty || presentation != nil)
                Button("Folien importieren", systemImage: "plus.rectangle.on.rectangle") { importing = true }
                Button("Prototyp-Labor", systemImage: "flask") { openWindow(id: "lab") }
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.svg, .folder],
                      allowsMultipleSelection: true) { result in
            importSlides(result)
        }
        .onAppear { canvasFocused = true }
        .onChange(of: document.project.slides) { _, newSlides in
            presentation?.controller.replaceSlides(newSlides, assets: document.assets)
        }
        .focusedSceneValue(\.startPresentation,
                           slides.isEmpty || presentation != nil ? nil : PresentationStarter(id: windowID) { startPresentation() })
    }

    /// F9: Sprechernotizen zur aktuellen Folie. Eigenes Textfeld: Pfeiltasten blättern hier nicht.
    private var notesEditor: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Notizen").font(.caption).foregroundStyle(.secondary)
            TextEditor(text: Binding(
                get: { currentSlide?.notes ?? "" },
                set: { if slides.indices.contains(index) { document.project.slides[index].notes = $0 } }
            ))
            .font(.body)
            .scrollContentBackground(.hidden)
            .overlay(alignment: .topLeading) {
                if currentSlide?.notes.isEmpty ?? true {
                    Text("Sprechernotizen zu dieser Folie …")
                        .foregroundStyle(.tertiary)
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                }
            }
            .disabled(currentSlide == nil)
        }
        .frame(height: 110)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    /// F4: Präsentation ab der aktuellen Folie.
    private func startPresentation() {
        guard !slides.isEmpty, presentation == nil else { return }
        let controller = PresentationController(slides: slides, assets: document.assets,
                                                fadeMs: document.project.settings.fadeMs, startIndex: index)
        let session = PresentationSession(controller: controller) { lastIndex in
            index = lastIndex
            presentation = nil
            canvasFocused = true
        }
        presentation = session
        session.start()
    }

    private func step(_ delta: Int) {
        guard !slides.isEmpty else { return }
        index = min(max(index + delta, 0), slides.count - 1)
    }

    /// F1: mehrere SVGs oder einen Ordner importieren, Reihenfolge nach Dateiname.
    private func importSlides(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result else { return }
        var found: [(name: String, data: Data)] = []
        let fm = FileManager.default

        for url in urls {
            let ok = url.startAccessingSecurityScopedResource()
            defer { if ok { url.stopAccessingSecurityScopedResource() } }
            let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
            let files = isDir
                ? ((try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? [])
                : [url]
            for file in files where file.pathExtension.lowercased() == "svg" {
                if let data = try? Data(contentsOf: file) {
                    found.append((file.lastPathComponent, data))
                }
            }
        }

        guard !found.isEmpty else {
            importError = "Keine SVG-Dateien gefunden."
            return
        }
        importError = ""
        let firstNew = slides.count
        for item in found.sorted(by: { $0.name.localizedStandardCompare($1.name) == .orderedAscending }) {
            var path = "slides/\(item.name)"
            var n = 2
            while document.assets[path] != nil {
                path = "slides/\(n)-\(item.name)"
                n += 1
            }
            document.assets[path] = item.data
            document.project.slides.append(Slide(id: UUID().uuidString, file: path))
        }
        index = firstNew
        canvasFocused = true
    }
}

extension FocusedValues {
    /// Für den Menübefehl «Präsentieren» (⌘↩) im aktiven Dokumentfenster.
    @Entry var startPresentation: PresentationStarter?
}

/// Vergleichbar über die Fenster-ID, damit SwiftUI die Menüs nicht bei jeder Änderung neu aufbaut.
struct PresentationStarter: Equatable {
    let id: UUID
    let run: () -> Void
    static func == (a: Self, b: Self) -> Bool { a.id == b.id }
}
