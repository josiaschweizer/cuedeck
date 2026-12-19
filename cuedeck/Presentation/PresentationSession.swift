//
//  PresentationSession.swift
//  cuedeck
//
//  Öffnet und verwaltet die beiden Präsentationsfenster (Beamer und Referentenansicht),
//  leitet Tasten über den KeyRouter an den PresentationController und reagiert auf Bildschirmwechsel.
//

import AppKit
import SwiftUI

/// Fenster, das Präsentationstasten abfängt, bevor SwiftUI-Steuerelemente sie sehen.
final class PresentationWindow: NSWindow {
    var router = KeyRouter.standard
    var onAction: ((PresentationAction) -> Void)?
    /// Nur beim Beamer: Linksklick = weiter, Rechtsklick = zurück.
    var clickNavigates = false
    var allowsKey = true

    override var canBecomeKey: Bool { allowsKey }
    override var canBecomeMain: Bool { allowsKey }

    override func sendEvent(_ event: NSEvent) {
        if let action = router.action(for: event), let onAction {
            onAction(action)
            return
        }
        if clickNavigates, let onAction {
            switch event.type {
            case .leftMouseDown: onAction(.next); return
            case .rightMouseDown: onAction(.previous); return
            default: break
            }
        }
        super.sendEvent(event)
    }
}

final class PresentationSession: NSObject, NSWindowDelegate {
    let controller: PresentationController
    private let onEnd: (Int) -> Void
    private var beamerWindow: PresentationWindow?
    private var presenterWindow: PresentationWindow?
    private weak var documentWindow: NSWindow?
    private var screenObserver: NSObjectProtocol?
    private var ended = false
    private var presenterPlaced = false

    init(controller: PresentationController, onEnd: @escaping (Int) -> Void) {
        self.controller = controller
        self.onEnd = onEnd
    }

    func start() {
        documentWindow = NSApp.keyWindow

        let presenter = PresentationWindow(contentRect: NSRect(x: 0, y: 0, width: 1200, height: 760),
                                           styleMask: [.titled, .closable, .miniaturizable, .resizable],
                                           backing: .buffered, defer: false)
        presenter.title = "Referentenansicht"
        presenter.isReleasedWhenClosed = false
        presenter.delegate = self
        presenter.contentView = NSHostingView(rootView: PresenterView(controller: controller) { [weak self] in
            self?.perform($0)
        })
        presenter.onAction = { [weak self] in self?.perform($0) }
        presenterWindow = presenter

        let beamer = PresentationWindow(contentRect: NSScreen.main?.frame ?? .zero,
                                        styleMask: [.borderless],
                                        backing: .buffered, defer: false)
        beamer.isReleasedWhenClosed = false
        beamer.backgroundColor = .black
        beamer.isOpaque = true
        beamer.hasShadow = false
        beamer.level = .screenSaver
        beamer.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        beamer.clickNavigates = true
        beamer.contentView = NSHostingView(rootView: BeamerView(controller: controller))
        beamer.onAction = { [weak self] in self?.perform($0) }
        beamerWindow = beamer

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.layoutWindows() }
        }

        layoutWindows()
        NSCursor.setHiddenUntilMouseMoves(true)
    }

    func perform(_ action: PresentationAction) {
        switch action {
        case .next:
            controller.next()
            hideCursorOnBeamer()
        case .previous:
            controller.previous()
            hideCursorOnBeamer()
        case .digit(let d):
            controller.typeDigit(d)
        case .confirm:
            controller.confirmDigits()
            hideCursorOnBeamer()
        case .escape:
            if !controller.clearDigits() { end() }
        case .toggleBeamer:
            if controller.screenCount < 2 {
                controller.beamerVisible.toggle()
                layoutWindows()
            } else {
                controller.blackout.toggle()
            }
        case .swapScreens:
            guard controller.screenCount >= 2 else { return }
            controller.swapped.toggle()
            layoutWindows()
        }
    }

    /// Fenster auf die Bildschirme verteilen: Beamer auf den zweiten, Referentenansicht auf den Hauptbildschirm.
    /// Bei nur einem Bildschirm liegt der Beamer im Vollbild vor der Referentenansicht (Taste B blendet ihn aus).
    private func layoutWindows() {
        guard !ended, let beamer = beamerWindow, let presenter = presenterWindow else { return }
        let screens = NSScreen.screens
        guard let primary = screens.first else { return }
        controller.screenCount = screens.count

        // Folien in der Auflösung des Beamer-Bildschirms rendern (16:9 eingepasst).
        let beamerScreen = screens.count >= 2
            ? (controller.swapped ? primary : (screens.first { $0 != primary } ?? primary))
            : primary
        let fitted = min(beamerScreen.frame.width, beamerScreen.frame.height * 16 / 9)
        controller.images.update(pixelWidth: Int(fitted * beamerScreen.backingScaleFactor))

        if screens.count >= 2 {
            let other = screens.first { $0 != primary } ?? primary
            let beamerScreen = controller.swapped ? primary : other
            let presenterScreen = controller.swapped ? other : primary
            controller.beamerVisible = true
            beamer.setFrame(beamerScreen.frame, display: true)
            presenter.setFrame(presenterScreen.visibleFrame, display: true)
            beamer.orderFrontRegardless()
            presenter.makeKeyAndOrderFront(nil)
        } else {
            controller.blackout = false
            beamer.setFrame(primary.frame, display: true)
            if !presenterPlaced {
                let size = NSSize(width: min(1200, primary.visibleFrame.width), height: min(760, primary.visibleFrame.height))
                presenter.setFrame(NSRect(x: primary.visibleFrame.midX - size.width / 2,
                                          y: primary.visibleFrame.midY - size.height / 2,
                                          width: size.width, height: size.height), display: true)
            } else if !primary.visibleFrame.intersects(presenter.frame) {
                presenter.center()
            }
            presenter.makeKeyAndOrderFront(nil)
            if controller.beamerVisible {
                beamer.makeKeyAndOrderFront(nil)
                NSCursor.setHiddenUntilMouseMoves(true)
            } else {
                beamer.orderOut(nil)
                NSCursor.setHiddenUntilMouseMoves(false)
            }
        }
        presenterPlaced = true
    }

    private func hideCursorOnBeamer() {
        guard let beamer = beamerWindow, beamer.isVisible,
              beamer.frame.contains(NSEvent.mouseLocation) else { return }
        NSCursor.setHiddenUntilMouseMoves(true)
    }

    /// Beide Fenster schliessen, Cursor zeigen, Dokument zeigt die zuletzt präsentierte Folie.
    func end(closingPresenter: Bool = true) {
        guard !ended else { return }
        ended = true
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        screenObserver = nil
        controller.clearDigits()
        presenterWindow?.delegate = nil
        presenterWindow?.onAction = nil
        beamerWindow?.onAction = nil
        beamerWindow?.orderOut(nil)
        presenterWindow?.orderOut(nil)
        beamerWindow?.close()
        if closingPresenter { presenterWindow?.close() }
        beamerWindow = nil
        presenterWindow = nil
        NSCursor.setHiddenUntilMouseMoves(false)
        controller.images.close()
        documentWindow?.makeKeyAndOrderFront(nil)
        onEnd(controller.index)
    }

    // Schliessknopf der Referentenansicht beendet die Präsentation.
    func windowWillClose(_ notification: Notification) {
        end(closingPresenter: false)
    }
}
