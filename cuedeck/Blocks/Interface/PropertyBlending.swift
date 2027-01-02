import Foundation

/// How properties change from one block to another in a magic move, derived from their descriptions alone.
nonisolated extension [PropertyDescription] {
    /// The later values on their way from the earlier ones. nil if a difference cannot change gradually, such as another
    /// text or font.
    func blend(_ earlier: PropertyValues, _ later: PropertyValues, _ progress: Double) -> PropertyValues? {
        let progress = Swift.min(Swift.max(progress, 0), 1)
        var result = later
        for property in self {
            if case .automatic = property.kind { continue }
            guard property.applies(to: earlier) || property.applies(to: later) else { continue }
            let (old, new) = (property.meaning(in: earlier), property.meaning(in: later))
            if old == new { continue }
            guard let old, let new, let value = property.blend(old, new, progress) else { return nil }
            result[property.name] = value
        }
        return result
    }

    /// What a block shows, regardless of its look: its texts, files, timers and devices, or everything if it has none.
    func content(of values: PropertyValues) -> String? {
        let parts = compactMap { property -> String? in
            switch property.kind {
            case .text, .markup, .timer, .source, .media: values[property.name]?.stringValue ?? ""
            default: nil
            }
        }
        if !parts.isEmpty { return parts.allSatisfy(\.isEmpty) ? nil : parts.joined(separator: "\n") }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let described = values.filter { entry in contains { $0.name == entry.key } }
        return (try? encoder.encode(described)).map { String(decoding: $0, as: UTF8.self) }
    }
}

nonisolated extension PropertyDescription {
    /// The value in a form that can be compared; what is missing or unreadable counts as the standard.
    fileprivate func meaning(in values: PropertyValues) -> JSONValue? {
        let value = values[name].flatMap { accepts($0) ? $0 : nil } ?? standard
        switch kind {
        case .number: return value.flatMap(Double.init(json:))?.json
        case .color: return value?.stringValue.map { .string($0.uppercased()) }
        case .area: return value ?? .object(["x": 0, "y": 0, "w": 100, "h": 100])
        case .group: return value ?? (switchedOn == nil ? .object([:]) : nil)
        default: return value
        }
    }

    fileprivate func blend(_ old: JSONValue, _ new: JSONValue, _ progress: Double) -> JSONValue? {
        switch kind {
        case .number: return Self.number(old, new, progress)
        case .color:
            guard let old = old.stringValue, let new = new.stringValue else { return nil }
            return Self.color(old, new, progress)
        case .area:
            guard let old = old.objectValue, let new = new.objectValue else { return nil }
            var result = new
            for name in ["x", "y", "w", "h"] {
                guard let a = old[name], let b = new[name], let value = Self.number(a, b, progress) else { return nil }
                result[name] = value
            }
            return .object(result)
        case .group(let properties, _):
            guard let old = old.objectValue, let new = new.objectValue else { return nil }
            return properties.blend(old, new, progress).map(JSONValue.object)
        default: return nil
        }
    }

    private static func number(_ old: JSONValue, _ new: JSONValue, _ progress: Double) -> JSONValue? {
        guard let old = Double(json: old), let new = Double(json: new) else { return nil }
        return (old + (new - old) * progress).json
    }

    private static func color(_ old: String, _ new: String, _ progress: Double) -> JSONValue? {
        func channels(_ hex: String) -> [Double]? {
            let digits = hex.dropFirst()
            guard let value = UInt32(digits.count == 6 ? digits + "FF" : digits, radix: 16) else { return nil }
            return [24, 16, 8, 0].map { Double(value >> $0 & 0xFF) }
        }
        guard let old = channels(old), let new = channels(new) else { return nil }
        let mixed = zip(old, new).map { Int(($0 + ($1 - $0) * progress).rounded()) }
        return .string("#" + mixed.map { String(format: "%02X", $0) }.joined())
    }
}
