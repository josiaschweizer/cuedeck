import AppKit
import SwiftUI

/// Window that intercepts presentation keys before SwiftUI controls see them.
final class PresentationWindow: NSWindow {
    /// Resolves a key press; set by the session so project keys and their current applicability are used.
    var resolveKey: (NSEvent) -> PresentationAction? = { KeyRouter.standard.action(for: $0) }
    var onAction: ((PresentationAction) -> Void)?
    /// Projector only: left click goes forward, right click goes back.
    var clickNavigates = false
    var allowsKey = true

    override var canBecomeKey: Bool { allowsKey }
    override var canBecomeMain: Bool { allowsKey }

    override func sendEvent(_ event: NSEvent) {
        if let action = resolveKey(event), let onAction {
            onAction(action)
            return
        }
        if clickNavigates, let onAction {
            switch event.type {
            case .leftMouseDown:
                onAction(.next)
                return
            case .rightMouseDown:
                onAction(.previous)
                return
            default: break
            }
        }
        super.sendEvent(event)
    }
}

/// Opens and manages the projector and presenter windows, routes keys through `KeyRouter` to the controller
/// and reacts to screen changes.
final class PresentationSession: NSObject, NSWindowDelegate {
    let controller: PresentationController
    private let onEnd: (Int) -> Void
    private var projectorWindow: PresentationWindow?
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

        let presenter = PresentationWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1200, height: 760),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered, defer: false)
        presenter.title = "Referentenansicht"
        presenter.isReleasedWhenClosed = false
        presenter.delegate = self
        presenter.contentView = NSHostingView(
            rootView: PresenterView(controller: controller) { [weak self] in
                self?.perform($0)
            })
        presenter.onAction = { [weak self] in self?.perform($0) }
        presenter.resolveKey = { [weak self] in self?.resolveKey($0) }
        presenterWindow = presenter

        let projector = PresentationWindow(
            contentRect: NSScreen.main?.frame ?? .zero,
            styleMask: [.borderless],
            backing: .buffered, defer: false)
        projector.isReleasedWhenClosed = false
        projector.backgroundColor = .black
        projector.isOpaque = true
        projector.hasShadow = false
        projector.level = .screenSaver
        projector.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        projector.clickNavigates = true
        projector.contentView = NSHostingView(rootView: ProjectorView(controller: controller))
        projector.onAction = { [weak self] in self?.perform($0) }
        projector.resolveKey = { [weak self] in self?.resolveKey($0) }
        projectorWindow = projector

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.layoutWindows() }
        }

        layoutWindows()
        NSCursor.setHiddenUntilMouseMoves(true)
        controller.sources.start()
    }

    private func resolveKey(_ event: NSEvent) -> PresentationAction? {
        controller.router.action(for: event) { [controller] in controller.canPerform($0) }
    }

    func perform(_ action: PresentationAction) {
        switch action {
        case .next:
            controller.next()
            hideCursorOnProjector()
        case .previous:
            controller.previous()
            hideCursorOnProjector()
        case .digit(let digit):
            controller.typeDigit(digit)
        case .confirm:
            controller.confirmDigits()
            hideCursorOnProjector()
        case .escape:
            if !controller.clearDigits() { end() }
        case .toggleProjector:
            if controller.screenCount < 2 {
                controller.projectorVisible.toggle()
                layoutWindows()
            } else {
                controller.blackout.toggle()
            }
        case .swapScreens:
            guard controller.screenCount >= 2 else { return }
            controller.swapped.toggle()
            layoutWindows()
        case .startGroup(let group):
            controller.timers.start(group: group)
        case .toggleTimer(let timer):
            controller.timers.toggle(timer)
        case .resetGroup(let group):
            controller.timers.reset(group: group)
        case .resetResults:
            confirmResetResults()
        case .switchSource(let slot):
            controller.sources.switchSource(slot)
        }
    }

    /// Asks first because the results cannot be recovered. A sheet keeps the presentation running
    /// (a modal alert would block timers) and receives keys itself, so Esc cancels instead of ending.
    func confirmResetResults() {
        // With one screen the projector window covers the presenter view, so the sheet goes on top of it.
        let coversPresenter = controller.screenCount < 2 && controller.projectorVisible
        guard let window = coversPresenter ? projectorWindow : presenterWindow, window.attachedSheet == nil else {
            return
        }
        let alert = NSAlert()
        alert.messageText = "Ergebnisse zurücksetzen?"
        alert.informativeText =
            "Die gestoppten Zeiten aller Timer werden gelöscht. Ergebnis-Bausteine zeigen danach wieder «?:??»."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Zurücksetzen")
        alert.addButton(withTitle: "Abbrechen")
        alert.buttons.first?.hasDestructiveAction = true
        alert.beginSheetModal(for: window) { [weak self] response in
            guard response == .alertFirstButtonReturn else { return }
            self?.controller.timers.resetResults()
        }
    }

    /// Puts the projector on the second screen and the presenter view on the main screen. With one screen
    /// the projector covers the presenter view in full screen (B hides it).
    private func layoutWindows() {
        guard !ended, let projector = projectorWindow, let presenter = presenterWindow else { return }
        let screens = NSScreen.screens
        guard let primary = screens.first else { return }
        controller.screenCount = screens.count

        // Render slides at the projector screen's resolution, fitted to 16:9.
        let projectorScreen =
            screens.count >= 2
            ? (controller.swapped ? primary : (screens.first { $0 != primary } ?? primary))
            : primary
        let fitted = min(projectorScreen.frame.width, projectorScreen.frame.height * 16 / 9)
        controller.images.update(pixelWidth: Int(fitted * projectorScreen.backingScaleFactor))

        if screens.count >= 2 {
            let other = screens.first { $0 != primary } ?? primary
            let presenterScreen = controller.swapped ? other : primary
            controller.projectorVisible = true
            projector.setFrame(projectorScreen.frame, display: true)
            presenter.setFrame(presenterScreen.visibleFrame, display: true)
            projector.orderFrontRegardless()
            presenter.makeKeyAndOrderFront(nil)
        } else {
            controller.blackout = false
            projector.setFrame(primary.frame, display: true)
            if !presenterPlaced {
                let size = NSSize(
                    width: min(1200, primary.visibleFrame.width), height: min(760, primary.visibleFrame.height))
                presenter.setFrame(
                    NSRect(
                        x: primary.visibleFrame.midX - size.width / 2,
                        y: primary.visibleFrame.midY - size.height / 2,
                        width: size.width, height: size.height), display: true)
            } else if !primary.visibleFrame.intersects(presenter.frame) {
                presenter.center()
            }
            presenter.makeKeyAndOrderFront(nil)
            if controller.projectorVisible {
                projector.makeKeyAndOrderFront(nil)
                NSCursor.setHiddenUntilMouseMoves(true)
            } else {
                projector.orderOut(nil)
                NSCursor.setHiddenUntilMouseMoves(false)
            }
        }
        presenterPlaced = true
    }

    private func hideCursorOnProjector() {
        guard let projector = projectorWindow, projector.isVisible,
            projector.frame.contains(NSEvent.mouseLocation)
        else { return }
        NSCursor.setHiddenUntilMouseMoves(true)
    }

    /// Closes both windows and shows the cursor; the document then shows the last presented slide.
    func end(closingPresenter: Bool = true) {
        guard !ended else { return }
        ended = true
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        screenObserver = nil
        controller.clearDigits()
        presenterWindow?.delegate = nil
        presenterWindow?.onAction = nil
        projectorWindow?.onAction = nil
        projectorWindow?.orderOut(nil)
        presenterWindow?.orderOut(nil)
        projectorWindow?.close()
        if closingPresenter { presenterWindow?.close() }
        projectorWindow = nil
        presenterWindow = nil
        NSCursor.setHiddenUntilMouseMoves(false)
        controller.images.close()
        controller.sources.stop()
        documentWindow?.makeKeyAndOrderFront(nil)
        onEnd(controller.index)
    }

    /// The presenter window's close button ends the presentation.
    func windowWillClose(_ notification: Notification) {
        end(closingPresenter: false)
    }
}
