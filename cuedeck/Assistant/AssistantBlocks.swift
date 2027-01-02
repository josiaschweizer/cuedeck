import Foundation
import Supabase

/// What AI apps get to know about blocks, built from the block definitions.
enum AssistantBlocks {
    /// Stands for the schema of a block in `tools.json`.
    private static let schemaMarker: AnyJSON = "{{block}}"
    /// Stands for the schema of an animation step.
    private static let animationMarker: AnyJSON = "{{animation}}"
    private static let transitionMarker: AnyJSON = "{{transition}}"
    /// Stands for the list of types in `guide.txt`.
    private static let guideMarker = "{{types}}"

    static func guide() -> String {
        let text = String(decoding: AssistantResources.data("guide.txt"), as: UTF8.self)
        let types = BlockRegistry.definitions.map { definition in
            let names = definition.properties.filter { !$0.isAutomatic }.map(\.name)
            return "- \(definition.type): \(definition.help) Properties: \(names.joined(separator: ", "))."
        }
        return text.replacing(guideMarker, with: types.joined(separator: "\n"))
    }

    static func tools() -> AnyJSON {
        let tools = (try? JSONDecoder().decode(AnyJSON.self, from: AssistantResources.data("tools.json"))) ?? []
        let schemas = [
            (schemaMarker, schema()), (animationMarker, animationSchema()), (transitionMarker, transitionSchema()),
        ]
        return schemas.reduce(tools) { replacing($1.0, in: $0, with: $1.1) }
    }

    private static func replacing(_ marker: AnyJSON, in value: AnyJSON, with schema: AnyJSON) -> AnyJSON {
        switch value {
        case marker: schema
        case .array(let values): .array(values.map { replacing(marker, in: $0, with: schema) })
        case .object(let fields): .object(fields.mapValues { replacing(marker, in: $0, with: schema) })
        default: value
        }
    }

    // MARK: - Schema

    private static func schema() -> AnyJSON {
        let definitions = BlockRegistry.definitions
        let percent = "Percent of the slide"
        return [
            "type": "object", "required": ["type", "x", "y", "w"],
            "properties": [
                "id": described(
                    "string",
                    "Keep it for existing blocks; leave out for new ones. An element that stays the same from one slide "
                        + "to the next should have the same id on both."),
                "type": [
                    "type": "string", "enum": .array(definitions.map { .string($0.type) }),
                    "description": .string(
                        definitions.map { "\($0.type): \($0.help)" }.joined(separator: " ")
                            + " Later blocks lie in front of earlier ones."),
                ],
                "x": described("number", "Left edge. \(percent) width (0–100)."),
                "y": described("number", "Top edge. \(percent) height."),
                "w": described("number", "\(percent) width."),
                "h": described(
                    "number",
                    "\(percent) height. May be left out for image (keeps the picture's shape), text (grows with the "
                        + "text) and line (horizontal)."),
                "opacity": described("number", "0–1, default 1."),
                "rotation": described("number", "Degrees clockwise around the center."),
                "file": described(
                    "string",
                    "image: absolute path of a PNG, JPEG, SVG, HEIC, TIFF, GIF or WebP file to put in. The user may be "
                        + "asked for access to the folder."),
                "properties": [
                    "type": "object", "description": "What belongs to the type; each description names its types.",
                    "properties": .object(properties(of: definitions)),
                ],
            ],
        ]
    }

    private static func choice(_ values: [String], _ help: String) -> AnyJSON {
        ["type": "string", "enum": .array(values.map { .string($0) }), "description": .string(help)]
    }

    private static func transitionSchema() -> AnyJSON {
        [
            "type": "object", "required": ["effect"],
            "description": "How this slide replaces the one before it. Replaces the slide's whole transition.",
            "properties": [
                "effect": choice(
                    SlideChange.effects,
                    "none: at once. fade: cross-fade, the default. push: pushes the old slide out. cover: slides over "
                        + "the old one. wipe: uncovered from an edge. magic: blocks that are on both slides move to "
                        + "their new place and change size and color on the way, all others fade."),
                "direction": choice(
                    AnimationCheck.directions,
                    "For push, cover and wipe: the side the new slide comes from. Default: right."),
                "durationMs": described(
                    "number",
                    "Default: 800 for magic, 500 for push, cover and wipe, the cross-fade of the presentation for fade."
                ),
                "curve": choice(AnimationCheck.curves, "Default: easeInOut."),
            ],
        ]
    }

    private static func animationSchema() -> AnyJSON {
        [
            "type": "object", "required": ["element"],
            "properties": [
                "id": described("string", "Keep it for existing steps; leave out for new ones."),
                "element": described("string", "Id of a block on this slide."),
                "kind": choice(
                    AnimationCheck.kinds,
                    "in: appears (invisible before). out: disappears. change: moves, grows or fades to \"to\". emphasis: "
                        + "draws attention. Default: in."),
                "effect": choice(
                    AnimationCheck.appearing + AnimationCheck.emphasizing,
                    "For in and out: fade, move (from or to outside the slide), scale, wipe (uncovers or covers from an "
                        + "edge). For emphasis: pulse, or dim (all other blocks get darker until the next click). "
                        + "Default: fade."),
                "direction": choice(
                    AnimationCheck.directions, "For move and wipe: the side it comes from or goes to. Default: left."),
                "trigger": choice(
                    AnimationCheck.triggers,
                    "click: waits for the next click. withPrevious: starts together with the step before. afterPrevious: "
                        + "when all steps before it in the same click have ended. The first steps of a slide without "
                        + "click run by themselves when it appears. Default: click."),
                "durationMs": described("number", "Default: 400."),
                "delayMs": described("number", "Wait before it starts. Default: 0."),
                "curve": choice(AnimationCheck.curves, "spring goes a little too far and back. Default: easeInOut."),
                "byPart": described(
                    "boolean", "For in, blocks of several lines: each line appears with its own click (or by itself)."),
                "to": [
                    "type": "object",
                    "description": .string(
                        "For change: the state at the end, always relative to the block's own x, y, w, h and opacity, not "
                            + "to the step before. Missing values stay as they are."),
                    "properties": [
                        "dx": described("number", "Shift to the right in percent of the slide's width."),
                        "dy": described("number", "Shift down in percent of the slide's height."),
                        "scale": described("number", "Factor around the center, 1 is the block's own size."),
                        "opacity": described("number", "Factor of the block's own opacity, 0–1."),
                    ],
                ],
            ],
        ]
    }

    /// One entry per name, also if several types have a property of that name.
    private static func properties(of definitions: [any BlockDefinition]) -> JSONObject {
        var result: JSONObject = [:]
        let all = definitions.flatMap { definition in definition.properties.map { (definition.type, $0) } }
        for (_, property) in all where !property.isAutomatic && result[property.name] == nil {
            let same = all.filter { $0.1.name == property.name }
            let types = same.map(\.0).joined(separator: ", ")
            // Types may describe the same name differently, for example a style with or without lines.
            let widest = same.map(\.1).max { $0.nestedCount < $1.nestedCount } ?? property
            let help = same.map(\.1.help).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
            result[property.name] = widest.schema(help: "\(types): \(help.joined(separator: " "))")
        }
        return result
    }

    fileprivate static func described(_ type: String, _ help: String) -> AnyJSON {
        ["type": .string(type), "description": .string(help)]
    }
}

extension PropertyDescription {
    fileprivate var isAutomatic: Bool {
        if case .automatic = kind { true } else { false }
    }

    fileprivate var nestedCount: Int {
        if case .group(let nested, _) = kind { nested.count } else { 0 }
    }

    fileprivate func schema(help: String) -> AnyJSON {
        var fields: JSONObject = [:]
        var help = help
        switch kind {
        case .text, .markup, .font, .timer, .source, .media: fields["type"] = "string"
        case .color:
            fields["type"] = "string"
            if !help.contains("#RRGGBB") { help += " #RRGGBB" }
        case .number, .automatic: fields["type"] = "number"
        case .toggle: fields["type"] = "boolean"
        case .choice(let choices, _):
            fields["type"] = "string"
            fields["enum"] = .array(choices.map { .string($0.value) })
        case .dashes:
            fields["type"] = "array"
            fields["items"] = ["type": "number"]
        case .area:
            fields["type"] = "object"
            fields["required"] = ["x", "y", "w", "h"]
            fields["properties"] = .object(
                Dictionary(uniqueKeysWithValues: ["x", "y", "w", "h"].map { ($0, ["type": "number"]) }))
        case .group(let nested, _):
            fields["type"] = "object"
            fields["properties"] = .object(
                Dictionary(uniqueKeysWithValues: nested.map { ($0.name, $0.schema(help: $0.help)) }))
        }
        if let standard, let text = standard.stringValue ?? Double(json: standard)?.formatted(.number.grouping(.never)),
            !text.isEmpty
        {
            help += " Default: \(text)."
        }
        let trimmed = help.trimmingCharacters(in: .whitespaces)
        if !trimmed.isEmpty { fields["description"] = .string(trimmed) }
        return .object(fields)
    }
}
