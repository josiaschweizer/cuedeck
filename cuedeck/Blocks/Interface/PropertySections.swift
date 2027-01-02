import SwiftUI

/// Inspector sections built from the description of a type's properties.
struct PropertySections: View {
    let title: String
    let properties: [PropertyDescription]
    let context: BlockInspectorContext

    var body: some View {
        if properties.contains(where: { $0.title != nil && !isSection($0) }) {
            Section(title) {
                PropertyFields(properties: properties.filter { !isSection($0) }, context: context)
            }
        }
        ForEach(properties.filter(isSection)) { property in
            if case .group(let nested, _) = property.kind, let title = property.title {
                Section(title) { PropertyFields(properties: nested, context: context, path: [property.name]) }
            }
        }
    }

    private func isSection(_ property: PropertyDescription) -> Bool {
        if case .group(_, true) = property.kind { true } else { false }
    }
}

/// One control per property that has a title.
struct PropertyFields: View {
    let properties: [PropertyDescription]
    let context: BlockInspectorContext
    var path: [String] = []

    private static let pixelFormat = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...1))

    var body: some View {
        ForEach(properties) { property in
            if let title = property.title, property.applies(to: values) {
                if let value = property.switchedOn {
                    Toggle(
                        title,
                        isOn: Binding(
                            get: { values[property.name] != nil },
                            set: { isOn in set(property.name, isOn ? value : nil, title) }))
                    if values[property.name] != nil { field(for: property, title: isGroup(property) ? title : "Farbe") }
                } else {
                    field(for: property, title: title)
                }
            }
        }
    }

    private var values: PropertyValues {
        path.reduce(context.block.properties) { $0[$1]?.objectValue ?? [:] }
    }

    private func isGroup(_ property: PropertyDescription) -> Bool {
        if case .group = property.kind { true } else { false }
    }

    private func set(_ name: String, _ value: JSONValue?, _ title: String) {
        context.change("\(title) ändern", at: path) { values, _ in values[name] = value }
    }

    // MARK: - Controls

    @ViewBuilder
    private func field(for property: PropertyDescription, title: String) -> some View {
        switch property.kind {
        case .text:
            LabeledContent(title) {
                CommitTextField(
                    title: title, text: values[property: property.name] ?? "", prompt: property.standard?.stringValue
                ) { set(property.name, $0.isEmpty ? nil : .string($0), title) }
                .labelsHidden()
            }
        case .number(let range, let unit):
            number(property, title: title, range: range, unit: unit)
        case .toggle:
            Toggle(
                title,
                isOn: Binding(
                    get: { values[property: property.name] ?? (property.standard == true) },
                    set: { set(property.name, .bool($0) == (property.standard ?? false) ? nil : .bool($0), title) }))
        case .color:
            DeferredColorPicker(
                title: title, hex: values[property: property.name],
                fallback: property.standard?.stringValue.flatMap(Color.init(hex:)) ?? .white
            ) { set(property.name, .string($0), title) }
        case .font:
            Picker(title, selection: name(property, title: title)) {
                ForEach(families(with: values[property: property.name] ?? ""), id: \.self) { family in
                    Text(family.isEmpty ? "System" : family).tag(family)
                }
            }
        case .choice(let choices, let isSegmented):
            choice(property, title: title, choices: choices, isSegmented: isSegmented)
        case .dashes:
            Toggle(
                title,
                isOn: Binding(
                    get: { Stroke(values: values).dash?.isEmpty == false },
                    set: { isOn in
                        let width = Stroke(values: values).width ?? Stroke.defaultWidth
                        set(property.name, isOn ? [width * 3, width * 2].json : nil, title)
                    }))
        case .timer: TimerPicker(name: property.name, title: title, context: context, path: path)
        case .source: SourcePicker(name: property.name, title: title, context: context, path: path)
        case .group(let nested, _):
            // Type-erased, because a view cannot contain itself.
            AnyView(PropertyFields(properties: nested, context: context, path: path + [property.name]))
        case .markup, .media, .area, .automatic: EmptyView()
        }
    }

    private func number(
        _ property: PropertyDescription, title: String, range: ClosedRange<Double>, unit: String
    ) -> some View {
        LabeledContent(title) {
            HStack(spacing: 4) {
                TextField(
                    title,
                    value: Binding(
                        get: { values[property: property.name] as Double? },
                        set: { value in
                            let limited = value.map { min(max($0, range.lowerBound), range.upperBound) }
                            set(property.name, limited?.json, title)
                        }),
                    format: Self.pixelFormat,
                    prompt: Text(
                        property.standard.flatMap(Double.init(json:))?.formatted(Self.pixelFormat) ?? "auto")
                )
                .labelsHidden()
                .multilineTextAlignment(.trailing)
                Text(unit).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private func choice(
        _ property: PropertyDescription, title: String, choices: [PropertyDescription.Choice], isSegmented: Bool
    ) -> some View {
        let picker = Picker(title, selection: name(property, title: title)) {
            ForEach(choices, id: \.value) { choice in
                if let systemImage = choice.systemImage {
                    Image(systemName: systemImage).accessibilityLabel(choice.title).tag(choice.value)
                } else {
                    Text(choice.title).tag(choice.value)
                }
            }
        }
        if isSegmented { picker.pickerStyle(.segmented) } else { picker }
    }

    private func name(_ property: PropertyDescription, title: String) -> Binding<String> {
        Binding(
            get: { values[property: property.name] ?? property.standard?.stringValue ?? "" },
            set: { set(property.name, $0.isEmpty ? nil : .string($0), title) })
    }

    /// The bundled families, plus the block's own if it names another installed font.
    private func families(with current: String) -> [String] {
        let bundled = ["Geist Mono", "Geist", ""]
        return bundled.contains(current) ? bundled : bundled + [current]
    }
}
