import SwiftUI

/// Properties of the selected block. Position and size are shown in slide pixels (1920 × 1080) like in Figma and
/// stored in percent.
struct BlockInspector: View {
    let block: Block
    let project: ProjectModel
    let editing: SlideEditing
    let onSelect: (String?) -> Void

    private static let fontFamilies = ["Geist Mono", "Geist", ""]
    private static let pixelFormat = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...1))

    var body: some View {
        Form {
            Section(BlockRegistry.type(block.type)?.title ?? block.type) {
                geometry
            }
            switch block.type {
            case "timer":
                timerSection
                textStyleSection
            case "timerResult":
                resultSection
                textStyleSection
            case "screen":
                screenSection
            default:
                Text("Unbekannter Bausteintyp «\(block.type)».").foregroundStyle(.secondary)
            }
            Section {
                HStack {
                    Button("Duplizieren") { onSelect(editing.duplicate(block.id)) }
                        .help("⌘D")
                    Spacer()
                    Button("Löschen", role: .destructive) {
                        editing.delete(block.id)
                        onSelect(nil)
                    }
                    .help("⌫")
                }
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Position and size

    private var geometry: some View {
        Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
            GridRow {
                pixelField("X", \.x, scale: BlockFrame.slideSize.width)
                pixelField("Y", \.y, scale: BlockFrame.slideSize.height)
            }
            GridRow {
                pixelField("B", \.w, scale: BlockFrame.slideSize.width, minimum: 1)
                pixelField("H", \.h, scale: BlockFrame.slideSize.height, minimum: 1)
            }
        }
    }

    private func pixelField(
        _ title: String, _ keyPath: WritableKeyPath<BlockFrame, Double>, scale: Double, minimum: Double = -10_000
    ) -> some View {
        HStack(spacing: 4) {
            Text(title).foregroundStyle(.secondary).frame(width: 14, alignment: .leading)
            TextField(
                title,
                value: Binding(
                    get: { (block.frame[keyPath: keyPath] * scale / 100 * 10).rounded() / 10 },
                    set: { pixels in
                        update("Position ändern") { $0.frame[keyPath: keyPath] = max(pixels, minimum) / scale * 100 }
                    }),
                format: Self.pixelFormat
            )
            .labelsHidden()
            .multilineTextAlignment(.trailing)
            Text("px").foregroundStyle(.secondary)
        }
    }

    // MARK: - Timer and result

    private var timerSection: some View {
        Section("Timer") {
            timerPicker
            if let id = block.timer, let timer = project.timers[id] {
                Picker(
                    "Gruppe",
                    selection: Binding(
                        get: { timer.group },
                        set: { group in editing.editor.apply("Gruppe ändern") { $0.timers[id]?.group = group } })
                ) {
                    ForEach(project.timerGroups.keys.sorted(), id: \.self) { group in
                        Text(project.groupTitle(group)).tag(group)
                    }
                    if project.timerGroups[timer.group] == nil {
                        Text("Keine Gruppe").tag(timer.group)
                    }
                }
                LabeledContent("Stopp / weiter") {
                    Text(keyText(timer.stopKeys)).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var resultSection: some View {
        Section("Ergebnis") {
            timerPicker
            LabeledContent("Platzhalter") {
                CommitTextField(title: "Platzhalter", text: block.placeholder ?? "", prompt: "?:??") { text in
                    update("Platzhalter ändern") { $0.placeholder = text.isEmpty ? nil : text }
                }
                .labelsHidden()
            }
        }
    }

    private var timerPicker: some View {
        HStack {
            Picker(
                "Timer",
                selection: Binding(
                    get: { block.timer },
                    set: { timer in update("Timer ändern") { $0.timer = timer } })
            ) {
                Text("Kein Timer").tag(String?.none)
                ForEach(sortedTimers, id: \.self) { id in
                    Text("\(project.groupTitle(project.timers[id]?.group ?? "")) · \(project.timerTitle(id))")
                        .tag(Optional(id))
                }
                if let id = block.timer, project.timers[id] == nil {
                    Text("«\(id)» fehlt").tag(Optional(id))
                }
            }
            Button("Neu", systemImage: "plus") {
                editing.editor.apply("Timer hinzufügen") { project in
                    let group = block.timer.flatMap { project.timers[$0]?.group }
                    let id = project.addTimer(group: group)
                    Self.setTimer(id, of: block.id, on: editing.slideIndex, in: &project)
                }
            }
            .labelStyle(.iconOnly)
            .help("Neuen Timer anlegen und hier verwenden")
        }
    }

    private var sortedTimers: [String] {
        project.timers.keys.sorted {
            let first = (project.timers[$0]?.group ?? "", project.timerTitle($0))
            let second = (project.timers[$1]?.group ?? "", project.timerTitle($1))
            return first < second
        }
    }

    private static func setTimer(_ timer: String, of blockID: String, on slide: Int, in project: inout ProjectModel) {
        guard project.slides.indices.contains(slide),
            let index = project.slides[slide].blocks.firstIndex(where: { $0.id == blockID })
        else { return }
        project.slides[slide].blocks[index].timer = timer
    }

    // MARK: - Text style

    private var style: TextStyle { block.style ?? TextStyle() }

    private var textStyleSection: some View {
        Section("Text") {
            Picker("Schrift", selection: styleBinding(\.font, default: "", name: "Schrift ändern")) {
                ForEach(fontFamilies, id: \.self) { family in
                    Text(family.isEmpty ? "System" : family).tag(family)
                }
            }
            Picker("Schnitt", selection: styleBinding(\.weight, default: "regular", name: "Schnitt ändern")) {
                ForEach(BlockFont.weights, id: \.self) { weight in
                    Text(BlockFont.face(weight)).tag(weight)
                }
            }
            LabeledContent("Grösse") {
                HStack(spacing: 4) {
                    TextField(
                        "Grösse", value: optionalStyleBinding(\.size, name: "Schriftgrösse ändern"),
                        format: Self.pixelFormat, prompt: Text("auto")
                    )
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    Text("px").foregroundStyle(.secondary)
                }
            }
            DeferredColorPicker(title: "Farbe", hex: style.color, fallback: .white) { hex in
                updateStyle("Farbe ändern") { $0.color = hex }
            }
            LabeledContent("Laufweite") {
                HStack(spacing: 4) {
                    TextField(
                        "Laufweite", value: optionalStyleBinding(\.letterSpacing, name: "Laufweite ändern"),
                        format: Self.pixelFormat, prompt: Text("0")
                    )
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    Text("%").foregroundStyle(.secondary)
                }
            }
            Picker("Ausrichtung", selection: styleBinding(\.align, default: "center", name: "Ausrichtung ändern")) {
                Image(systemName: "text.alignleft").tag("left")
                Image(systemName: "text.aligncenter").tag("center")
                Image(systemName: "text.alignright").tag("right")
            }
            .pickerStyle(.segmented)
        }
    }

    /// The bundled families, plus the block's own if it names another installed font.
    private var fontFamilies: [String] {
        let current = style.font ?? ""
        return Self.fontFamilies.contains(current) ? Self.fontFamilies : Self.fontFamilies + [current]
    }

    private func styleBinding(
        _ keyPath: WritableKeyPath<TextStyle, String?>, default value: String, name: String
    )
        -> Binding<String>
    {
        Binding(
            get: { style[keyPath: keyPath] ?? value },
            set: { newValue in updateStyle(name) { $0[keyPath: keyPath] = newValue.isEmpty ? nil : newValue } })
    }

    private func optionalStyleBinding(
        _ keyPath: WritableKeyPath<TextStyle, Double?>, name: String
    ) -> Binding<
        Double?
    > {
        Binding(
            get: { style[keyPath: keyPath] },
            set: { newValue in updateStyle(name) { $0[keyPath: keyPath] = newValue } })
    }

    private func updateStyle(_ name: String, _ change: (inout TextStyle) -> Void) {
        update(name) { block in
            var style = block.style ?? TextStyle()
            change(&style)
            block.style = style
        }
    }

    // MARK: - Screen

    private var screenSection: some View {
        Section("Bildschirm") {
            HStack {
                Picker(
                    "Quelle",
                    selection: Binding(
                        get: { block.source },
                        set: { source in update("Quelle ändern") { $0.source = source } })
                ) {
                    Text("Keine Quelle").tag(String?.none)
                    ForEach(project.sources.keys.sorted(), id: \.self) { id in
                        Text(project.slotTitle(id)).tag(Optional(id))
                    }
                    if let id = block.source, project.sources[id] == nil {
                        Text("«\(id)» fehlt").tag(Optional(id))
                    }
                }
                Button("Neu", systemImage: "plus") {
                    editing.editor.apply("Quellenplatz hinzufügen") { project in
                        let id = project.addSlot()
                        guard project.slides.indices.contains(editing.slideIndex),
                            let index = project.slides[editing.slideIndex].blocks.firstIndex(where: {
                                $0.id == block.id
                            })
                        else { return }
                        project.slides[editing.slideIndex].blocks[index].source = id
                    }
                }
                .labelStyle(.iconOnly)
                .help("Neuen Quellenplatz anlegen und hier verwenden")
            }
            Picker(
                "Darstellung",
                selection: Binding(
                    get: { block.fill ?? "fill" },
                    set: { fill in update("Darstellung ändern") { $0.fill = fill } })
            ) {
                Text("Füllen").tag("fill")
                Text("Einpassen").tag("fit")
            }
            .pickerStyle(.segmented)
            LabeledContent("Eckenradius") {
                HStack(spacing: 4) {
                    TextField(
                        "Eckenradius",
                        value: Binding(
                            get: { block.radius },
                            set: { radius in update("Eckenradius ändern") { $0.radius = radius.map { max($0, 0) } } }),
                        format: Self.pixelFormat, prompt: Text("0")
                    )
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    Text("px").foregroundStyle(.secondary)
                }
            }
            Toggle(
                "Dynamic Island",
                isOn: Binding(
                    get: { block.island ?? false },
                    set: { island in update("Dynamic Island ändern") { $0.island = island ? true : nil } }))
            DeferredColorPicker(title: "Hintergrund", hex: block.background, fallback: .black) { hex in
                update("Hintergrund ändern") { $0.background = hex }
            }
        }
    }

    // MARK: - Helpers

    private func update(_ name: String, _ change: (inout Block) -> Void) {
        editing.editor.updateBlock(block.id, onSlide: editing.slideIndex, name, change)
    }

    private func keyText(_ keys: [String]) -> String {
        keys.isEmpty ? "keine Taste (Reiter «Timer»)" : keys.map(PresentationKey.displayName).joined(separator: ", ")
    }
}
