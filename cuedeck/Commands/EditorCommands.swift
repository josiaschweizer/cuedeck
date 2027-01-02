import SwiftUI

/// The list of all commands. A new command needs one entry here; new block types come from `BlockRegistry`.
enum EditorCommands {
    static let selectionKey = ToolKey(character: "v")

    /// Without a document window (`actions` is nil), most commands are there but disabled.
    static func all(_ actions: EditorActions?, openWindow: OpenWindowAction) -> [EditorCommand] {
        insert(actions) + edit(actions) + arrange(actions) + slide(actions) + animation(actions)
            + presentation(actions) + view(actions) + windows(openWindow)
    }

    private static func insert(_ actions: EditorActions?) -> [EditorCommand] {
        BlockRegistry.presets.enumerated().map { position, preset in
            let section = BlockPreset.Group.allCases.firstIndex(of: preset.group) ?? position
            return EditorCommand(
                id: "insert.\(preset.id)", title: preset.title, systemImage: preset.systemImage, menu: .insert,
                section: section, keywords: "Einfügen Hinzufügen Baustein \(preset.keywords)", key: preset.key,
                isEnabled: actions.map { $0.state.isEditable && $0.slide != nil } ?? false
            ) { actions?.insert(preset.id) }
        }
    }

    private static func edit(_ actions: EditorActions?) -> [EditorCommand] {
        let hasSelection = selectedCount(actions) > 0
        return [
            EditorCommand(
                id: "edit.search", title: "Suchen und Befehle …", systemImage: "magnifyingglass", menu: .edit,
                shortcut: KeyboardShortcut("k"), isEnabled: actions != nil
            ) { actions?.state.isSearching.toggle() },
            EditorCommand(
                id: "edit.duplicate", title: "Baustein duplizieren", systemImage: "plus.square.on.square", menu: .edit,
                section: 1, keywords: "Kopieren Verdoppeln", shortcut: KeyboardShortcut("d"), isEnabled: hasSelection
            ) { actions?.duplicateBlocks() },
            // No shortcut: a plain ⌫ in a menu would also fire while typing; the slide handles it itself.
            EditorCommand(
                id: "edit.delete", title: "Baustein löschen", systemImage: "trash", menu: .edit, section: 1,
                keywords: "Entfernen", isEnabled: hasSelection
            ) { actions?.deleteBlocks() },
        ]
    }

    private static func arrange(_ actions: EditorActions?) -> [EditorCommand] {
        let count = selectedCount(actions)
        return BlockArrangement.allCases.map { arrangement in
            EditorCommand(
                id: "arrange.\(arrangement.rawValue)", title: arrangement.title, systemImage: arrangement.systemImage,
                menu: .arrange, section: arrangement.section, keywords: "Anordnen Ebene",
                shortcut: arrangement.shortcut, isEnabled: count >= arrangement.minimumCount
            ) { actions?.arrange(arrangement) }
        }
    }

    private static func slide(_ actions: EditorActions?) -> [EditorCommand] {
        let isEditable = actions?.state.isEditable ?? false
        let canEdit = actions?.state.canEdit ?? false
        let index = actions?.state.index ?? 0
        let count = actions?.slides.count ?? 0
        let slide = actions?.slide
        return [
            EditorCommand(
                id: "slide.new", title: "Neue Folie", systemImage: "plus.rectangle", menu: .slide,
                keywords: "Hinzufügen leer", shortcut: KeyboardShortcut("n", modifiers: [.command, .shift]),
                isEnabled: isEditable
            ) { actions?.addSlide() },
            EditorCommand(
                id: "slide.duplicate", title: "Folie duplizieren", systemImage: "rectangle.on.rectangle", menu: .slide,
                keywords: "Kopieren", isEnabled: isEditable && slide != nil
            ) { actions?.duplicateSlide() },
            EditorCommand(
                id: "slide.delete", title: "Folie löschen", systemImage: "trash", menu: .slide, keywords: "Entfernen",
                isEnabled: isEditable && slide != nil
            ) { actions?.deleteSlide() },
            EditorCommand(
                id: "slide.hide", title: slide?.hidden == true ? "Folie einblenden" : "Folie ausblenden",
                systemImage: slide?.hidden == true ? "eye" : "eye.slash", menu: .slide,
                keywords: "Überspringen verstecken", isEnabled: canEdit && slide != nil
            ) { actions?.toggleSlideHidden() },
            EditorCommand(
                id: "slide.previous", title: "Vorherige Folie", systemImage: "chevron.left", menu: .slide, section: 1,
                keywords: "Zurück", isEnabled: index > 0
            ) { actions?.step(-1) },
            EditorCommand(
                id: "slide.next", title: "Nächste Folie", systemImage: "chevron.right", menu: .slide, section: 1,
                keywords: "Weiter", isEnabled: index < count - 1
            ) { actions?.step(1) },
            EditorCommand(
                id: "slide.import", title: "Folien importieren …", systemImage: "plus.rectangle.on.rectangle",
                menu: .slide, section: 2, keywords: "Figma SVG PNG Bilder Dateien", isEnabled: canEdit
            ) { actions?.state.pickFiles(for: .slides) },
            EditorCommand(
                id: "slide.replace", title: "Folienbild ersetzen …", systemImage: "photo.badge.arrow.down",
                menu: .slide, section: 2, keywords: "Folie ersetzen SVG PNG", isEnabled: canEdit && slide != nil
            ) { actions?.state.pickFiles(for: .slidePicture(index)) },
            EditorCommand(
                id: "slide.removePicture", title: "Folienbild entfernen", systemImage: "rectangle.slash",
                menu: .slide, section: 2, isEnabled: isEditable && slide?.picture != nil
            ) { actions?.editing.removePicture() },
            EditorCommand(
                id: "slide.importBlocks", title: "Bausteine aus JSON laden …", systemImage: "curlybraces",
                menu: .slide, section: 2, keywords: "importieren", isEnabled: canEdit
            ) { actions?.state.pickFiles(for: .blocks) },
        ]
    }

    private static func animation(_ actions: EditorActions?) -> [EditorCommand] {
        let isEditable = actions?.state.isEditable ?? false
        let hasSelection = selectedCount(actions) > 0
        let add = AnimationPreset.allCases.map { preset in
            EditorCommand(
                id: "animation.\(preset.rawValue)", title: preset.title, systemImage: preset.systemImage,
                menu: .animation, keywords: "Animation Effekt", isEnabled: hasSelection
            ) { actions?.addAnimation(preset) }
        }
        return add + [
            EditorCommand(
                id: "animation.preview",
                title: actions?.state.preview.isRunning == true ? "Vorschau stoppen" : "Schritte abspielen",
                systemImage: actions?.state.preview.isRunning == true ? "stop.fill" : "play.fill", menu: .animation,
                section: 1, keywords: "Vorschau Animation",
                isEnabled: isEditable && actions?.slide?.animations.isEmpty == false
            ) { actions?.toggleAnimationPreview() },
            EditorCommand(
                id: "animation.previewTransition",
                title: actions?.state.transitionPreview.isRunning == true
                    ? "Übergang stoppen" : "Übergang abspielen",
                systemImage: "rectangle.righthalf.inset.filled.arrow.right", menu: .animation, section: 1,
                keywords: "Vorschau Zauberbewegen", isEnabled: isEditable && actions?.previousSlideIndex != nil
            ) { actions?.toggleTransitionPreview() },
            EditorCommand(
                id: "animation.transitionForAll", title: "Übergang auf alle Folien anwenden",
                systemImage: "square.stack.3d.up", menu: .animation, section: 2,
                isEnabled: isEditable && (actions?.slides.count ?? 0) > 1
            ) { actions?.editing.applyTransitionToAllSlides() },
        ]
    }

    private static func presentation(_ actions: EditorActions?) -> [EditorCommand] {
        let canEdit = actions?.state.canEdit ?? false
        var commands = [
            EditorCommand(
                id: "presentation.start", title: "Präsentieren", systemImage: "play.rectangle.fill",
                menu: .presentation, keywords: "Start proben Projektor",
                shortcut: KeyboardShortcut(.return, modifiers: .command),
                isEnabled: actions.map { !$0.slides.isEmpty && $0.state.presentation == nil } ?? false
            ) { actions?.startPresentation() },
            EditorCommand(
                id: "presentation.timers", title: "Timer und Gruppen …", systemImage: "stopwatch",
                menu: .presentation, section: 1, keywords: "Tasten Zeit", isEnabled: canEdit
            ) { actions?.state.sheet = .timers },
            EditorCommand(
                id: "presentation.devices", title: "Geräte der Präsentation …", systemImage: "iphone.gen3",
                menu: .presentation, section: 1, keywords: "iPhone Bildschirm", isEnabled: canEdit
            ) { actions?.state.sheet = .devices },
            EditorCommand(
                id: "presentation.resetResults", title: "Ergebnisse zurücksetzen …",
                systemImage: "arrow.counterclockwise", menu: .presentation, section: 1, keywords: "Timer Zeiten",
                isEnabled: actions != nil
            ) { actions?.state.confirmsResultsReset = true },
        ]
        if let share = share(actions) { commands.append(share) }
        commands.append(
            EditorCommand(
                id: "presentation.backups", title: "Sicherungen zeigen", systemImage: "clock.arrow.circlepath",
                menu: .presentation, section: 3, keywords: "Backup"
            ) { DeckBackups.showInFinder() })
        return commands
    }

    /// Shares an online presentation, or puts a copy of a normal file into the account. nil if neither is possible.
    static func share(_ actions: EditorActions?) -> EditorCommand? {
        guard let actions else { return nil }
        if actions.state.online.deckID != nil {
            guard actions.state.online.role == .owner else { return nil }
            return EditorCommand(
                id: "presentation.share", title: "Teilen …", systemImage: "person.crop.circle.badge.plus",
                menu: .presentation, section: 2, keywords: "Link online ansehen bearbeiten"
            ) { actions.state.sheet = .sharing }
        }
        guard AccountStore.shared.email != nil else { return nil }
        return EditorCommand(
            id: "presentation.upload", title: "Online stellen", systemImage: "icloud.and.arrow.up",
            menu: .presentation, section: 2, keywords: "Hochladen Konto teilen", isEnabled: !actions.state.isUploading
        ) { Task { await actions.uploadCopy() } }
    }

    private static func view(_ actions: EditorActions?) -> [EditorCommand] {
        let mode = actions?.state.mode
        let modes = EditorMode.allCases.map { other in
            EditorCommand(
                id: "view.\(other.rawValue)", title: other.title, systemImage: other.systemImage, menu: .view,
                keywords: "Modus Ansicht \(other.help)", shortcut: other.shortcut, isEnabled: actions != nil,
                isOn: mode == other
            ) { actions?.state.mode = other }
        }
        return modes + [
            EditorCommand(
                id: "view.notes", title: "Notizen", systemImage: "note.text", menu: .view, section: 1,
                keywords: "zeigen einblenden ausblenden Sprechernotizen", isEnabled: mode == .design,
                isOn: mode == .simple || mode == .design && actions?.state.showsNotes == true
            ) { actions?.state.showsNotes.toggle() },
            EditorCommand(
                id: "view.inspector", title: "Inspektor", systemImage: "sidebar.trailing", menu: .view, section: 1,
                keywords: "zeigen einblenden ausblenden Seitenleiste",
                shortcut: KeyboardShortcut("i", modifiers: [.command, .option]),
                isEnabled: mode?.hasInspector == true && actions?.state.canEdit == true,
                isOn: mode?.hasInspector == true && actions?.state.showsInspector == true
            ) { actions?.state.showsInspector.toggle() },
        ]
    }

    private static func windows(_ openWindow: OpenWindowAction) -> [EditorCommand] {
        [
            EditorCommand(
                id: "window.start", title: "Startfenster", systemImage: "house", menu: .window,
                keywords: "Letzte Präsentationen Konto öffnen",
                shortcut: KeyboardShortcut("o", modifiers: [.command, .shift])
            ) { openWindow(id: StartWindow.id) },
            EditorCommand(
                id: "window.devices", title: "Gerätemanager …", systemImage: "iphone.gen3.badge.play", menu: .window,
                keywords: "iPhone Reihenfolge Geräte", shortcut: KeyboardShortcut("i", modifiers: [.command, .shift])
            ) { openWindow(id: "devices") },
            EditorCommand(
                id: "window.lab", title: "Prototyp-Labor", systemImage: "flask", menu: .window,
                shortcut: KeyboardShortcut("l", modifiers: [.command, .shift])
            ) { openWindow(id: "lab") },
        ]
    }

    /// Blocks that commands act on. While typing in a block, they would act on the block instead of the text.
    private static func selectedCount(_ actions: EditorActions?) -> Int {
        guard let state = actions?.state, state.isEditable, !state.selection.isTyping else { return 0 }
        return state.selection.ids.count
    }
}

extension BlockArrangement {
    fileprivate var section: Int {
        Self.order.contains(self) ? 0 : Self.alignment.contains(self) ? 1 : 2
    }

    fileprivate var shortcut: KeyboardShortcut? {
        switch self {
        case .forward: KeyboardShortcut(.upArrow, modifiers: [.command, .option])
        case .backward: KeyboardShortcut(.downArrow, modifiers: [.command, .option])
        case .toFront: KeyboardShortcut(.upArrow, modifiers: [.command, .option, .shift])
        case .toBack: KeyboardShortcut(.downArrow, modifiers: [.command, .option, .shift])
        default: nil
        }
    }
}
