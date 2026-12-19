//
//  PresentationController.swift
//  cuedeck
//
//  Zustand einer laufenden Präsentation, geteilt von Beamer und Referentenansicht.
//

import Foundation
import Observation

@Observable
final class PresentationController {
    var slides: [Slide]
    var assets: [String: Data]
    var fadeMs: Int
    private(set) var index: Int
    /// Gesammelte Ziffern für «Nummer + Enter».
    private(set) var digitBuffer = ""
    let startDate = Date()

    // Fensterzustand, von der PresentationSession gesetzt.
    var screenCount = 1
    var beamerVisible = true
    var blackout = false
    var swapped = false

    @ObservationIgnored private var digitTimeout: Task<Void, Never>?
    /// Fertig gerenderte Folien für Beamer und Referentenansicht.
    @ObservationIgnored let images: SlideImageCache

    init(slides: [Slide], assets: [String: Data], fadeMs: Int, startIndex: Int) {
        self.slides = slides
        self.assets = assets
        self.fadeMs = fadeMs
        self.index = 0
        self.images = SlideImageCache(slides: slides.map { assets[$0.file] }, pixelWidth: 1920)
        let start = min(max(startIndex, 0), max(slides.count - 1, 0))
        // Ausgeblendete Startfolie: zur nächsten sichtbaren.
        if slides.indices.contains(start), slides[start].hidden,
           let visible = Self.firstVisible(in: slides, from: start, step: 1) ?? Self.firstVisible(in: slides, from: start, step: -1) {
            index = visible
        } else {
            index = start
        }
    }

    var count: Int { slides.count }
    var current: Slide? { slides.indices.contains(index) ? slides[index] : nil }
    var nextSlide: Slide? { nextVisibleIndex.map { slides[$0] } }
    var nextVisibleIndex: Int? { Self.firstVisible(in: slides, from: index + 1, step: 1) }
    var previousVisibleIndex: Int? { Self.firstVisible(in: slides, from: index - 1, step: -1) }

    /// SVG-Daten aller Folien in Reihenfolge, für die DeckWebView.
    var deck: [Data?] { slides.map { assets[$0.file] } }

    /// Was nach dem aktuellen Wechsel vermutlich als Nächstes gebraucht wird.
    var prefetchIndices: [Int] {
        var result: [Int] = []
        if let n = nextVisibleIndex {
            result.append(n)
            if let nn = Self.firstVisible(in: slides, from: n + 1, step: 1) { result.append(nn) }
        }
        if let p = previousVisibleIndex { result.append(p) }
        return result
    }

    func data(for slide: Slide?) -> Data? {
        slide.flatMap { assets[$0.file] }
    }

    func next() {
        clearDigits()
        if let n = nextVisibleIndex { index = n }
    }

    func previous() {
        clearDigits()
        if let p = previousVisibleIndex { index = p }
    }

    /// Direkter Sprung (auch auf ausgeblendete Folien, weil ausdrücklich gewählt).
    func go(to newIndex: Int) {
        guard slides.indices.contains(newIndex) else { return }
        index = newIndex
    }

    func typeDigit(_ digit: Int) {
        guard digitBuffer.count < 4 else { return }
        digitBuffer.append(String(digit))
        digitTimeout?.cancel()
        digitTimeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            self?.digitBuffer = ""
        }
    }

    /// Enter: zur eingegebenen Foliennummer springen (1-basiert, wie in der Folienliste).
    func confirmDigits() {
        defer { clearDigits() }
        guard let number = Int(digitBuffer) else { return }
        go(to: number - 1)
    }

    /// Gibt true zurück, wenn eine Eingabe verworfen wurde.
    @discardableResult
    func clearDigits() -> Bool {
        digitTimeout?.cancel()
        digitTimeout = nil
        guard !digitBuffer.isEmpty else { return false }
        digitBuffer = ""
        return true
    }

    /// Wenn sich die Folien im Dokument ändern (z. B. Notizen), ohne den aktuellen Index zu verlieren.
    func replaceSlides(_ newSlides: [Slide], assets newAssets: [String: Data]) {
        slides = newSlides
        assets = newAssets
        images.update(slides: deck)
        if !slides.indices.contains(index) { index = max(slides.count - 1, 0) }
    }

    private static func firstVisible(in slides: [Slide], from start: Int, step: Int) -> Int? {
        var i = start
        while slides.indices.contains(i) {
            if !slides[i].hidden { return i }
            i += step
        }
        return nil
    }
}
