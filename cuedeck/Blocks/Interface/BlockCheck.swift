import AppKit

/// Collects what is wrong with one block. First come the mistakes that follow from the description of the properties,
/// then those the type looks for itself.
struct BlockCheck {
    let document: CuedeckDocument
    /// Should be fixed.
    private(set) var problems: [String] = []
    /// May be intended.
    private(set) var hints: [String] = []

    init(_ block: Block, in document: CuedeckDocument) {
        self.document = document
        guard let definition = BlockRegistry.definition(for: block) else {
            problem("unknown type \"\(block.type)\".")
            return
        }
        if (block.w <= 0 || block.h <= 0) && definition.minimumSize > 0 || block.x < -0.5 || block.y < -0.5
            || block.x + block.w > 100.5 || block.y + block.h > 100.5
        {
            problem("reaches outside the slide.")
        }
        for name in block.unknown.keys.sorted() { hint("\"\(name)\" has no effect outside of \"properties\".") }
        check(definition.properties, of: block.properties)
        definition.check(block, &self)
    }

    mutating func problem(_ text: String) { problems.append(text) }
    mutating func hint(_ text: String) { hints.append(text) }

    private mutating func check(_ properties: [PropertyDescription], of values: PropertyValues, path: String = "") {
        for name in values.keys.sorted() {
            guard let property = properties.first(where: { $0.name == name }) else {
                hint("unknown property \"\(path)\(name)\".")
                continue
            }
            if let value = values[name], !property.accepts(value) {
                problem("property \"\(path)\(name)\" has an unusable value.")
            }
        }
        for property in properties {
            let id = values[property.name]?.stringValue
            switch property.kind {
            case .timer where id.flatMap { document.project.timers[$0] } == nil:
                problem("timer \"\(id ?? "")\" does not exist.")
            case .source where id.flatMap { document.project.sources[$0] } == nil:
                problem("device \"\(id ?? "")\" does not exist.")
            case .media where id.flatMap { document.assets[$0] } == nil: problem("the picture is missing.")
            case .choice(let choices, _):
                if let id, !choices.contains(where: { $0.value == id.lowercased() }) {
                    problem("property \"\(path)\(property.name)\" cannot be \"\(id)\".")
                }
            case .group(let nested, _):
                check(nested, of: values[property.name]?.objectValue ?? [:], path: "\(path)\(property.name).")
            default: break
            }
        }
    }

    mutating func checkFont(_ style: TextStyle?) {
        guard let family = style?.font, !family.isEmpty else { return }
        if BlockFont.resolve(family: family, weight: style?.weight, size: 20).familyName != family {
            hint("font \"\(family)\" is not installed on this Mac.")
        }
    }
}
