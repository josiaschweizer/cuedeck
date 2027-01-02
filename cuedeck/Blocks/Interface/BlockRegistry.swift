import SwiftUI
import UniformTypeIdentifiers

/// All block types. A new one needs one entry here.
enum BlockRegistry {
    /// In the order of the floating bar.
    static let definitions: [any BlockDefinition] = [
        TextBlock(), ShapeBlock(), LineBlock(), ImageBlock(), TimerBlock(), TimerResultBlock(), ScreenBlock(),
    ]

    private static let byType = Dictionary(uniqueKeysWithValues: definitions.map { ($0.type, $0) })

    /// nil for a type from a newer version.
    static func definition(for block: Block) -> (any BlockDefinition)? { byType[block.type] }

    static var presets: [BlockPreset] { definitions.flatMap(\.presets) }
    static func preset(_ id: String) -> BlockPreset? { presets.first { $0.id == id } }
    static var fileTypes: [UTType] { definitions.flatMap(\.fileTypes) }

    /// Unknown types render nothing instead of failing, so a file from a newer version still presents.
    static func view(for block: Block, part: Int? = nil) -> AnyView {
        guard let definition = definition(for: block) else { return AnyView(EmptyView()) }
        return part.map { definition.view(for: block, part: $0) } ?? definition.view(for: block)
    }

    static func partCount(of block: Block) -> Int { definition(for: block)?.partCount(of: block) ?? 1 }

    /// The later block on its way from the earlier one; nil if one has to fade into the other.
    static func blend(_ earlier: Block, _ later: Block, _ progress: Double) -> Block? {
        guard let properties = definition(for: later)?.blend(earlier, later, progress) else { return nil }
        var block = SlideChange.blend(earlier, later, progress)
        block.properties = properties
        return block
    }

    /// What a block shows, regardless of its look, to find it again on another slide.
    static func content(of block: Block) -> String? {
        definition(for: block)?.properties.content(of: block.properties)
    }

    static func title(of block: Block) -> String {
        definition(for: block)?.preset(for: block).title ?? block.type
    }

    static func content(ofFile url: URL) -> BlockContent? {
        definitions.lazy.compactMap { $0.content(ofFile: url) }.first
    }

    /// The first type that can use what is on the pasteboard, files before text.
    static func contents(of pasteboard: NSPasteboard, onlyFiles: Bool = false) -> [BlockContent] {
        let candidates = definitions.filter { !$0.fileTypes.isEmpty } + definitions.filter(\.fileTypes.isEmpty)
        return candidates.lazy.filter { !onlyFiles || !$0.fileTypes.isEmpty }
            .map { $0.contents(of: pasteboard) }.first { !$0.isEmpty } ?? []
    }

    static func timers(of block: Block) -> Set<String> {
        references(of: block) { if case .timer = $0 { true } else { false } }
    }

    static func sources(of block: Block) -> Set<String> {
        references(of: block) { if case .source = $0 { true } else { false } }
    }

    private static func references(
        of block: Block, where isWanted: (PropertyDescription.Kind) -> Bool
    ) -> Set<String> {
        definition(for: block)?.properties.references(in: block.properties, where: isWanted) ?? []
    }
}

extension ProjectModel {
    /// Lets the block types bring values up to date that follow from others, in all blocks changed since `old`, and
    /// removes the animations of blocks that were deleted.
    mutating func updateBlocks(since old: ProjectModel) {
        let before = Dictionary(old.slides.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for slide in slides.indices where before[slides[slide].id]?.blocks != slides[slide].blocks {
            let oldBlocks = before[slides[slide].id]?.blocks ?? []
            let deleted = Set(oldBlocks.map(\.id)).subtracting(slides[slide].blocks.map(\.id))
            if slides[slide].animations.contains(where: { deleted.contains($0.element) }) {
                slides[slide].removeAnimations { deleted.contains($0.element) }
            }
            for index in slides[slide].blocks.indices {
                let block = slides[slide].blocks[index]
                let old = oldBlocks.first { $0.id == block.id }
                guard old != block else { continue }
                BlockRegistry.definition(for: block)?.update(&slides[slide].blocks[index], since: old)
            }
        }
    }
}
