import SwiftUI
import UniformTypeIdentifiers

/// Everything the app knows about one block type. Editor, inspector, projector, checks, clipboard and the tools for AI
/// apps only use this interface; none of them asks for a certain type. A new type needs one folder with its definition
/// and one entry in `BlockRegistry`. See docs/BLOCKS.md.
protocol BlockDefinition {
    /// `Block.type` in the file.
    var type: String { get }
    /// Ways to create a block of this type; one entry each in the floating bar, the menu and the search.
    var presets: [BlockPreset] { get }
    var properties: [PropertyDescription] { get }
    /// What the type is for, for AI apps, in English.
    var help: String { get }

    func view(for block: Block) -> AnyView
    /// How many parts can appear one after the other, e.g. the lines of a text; 1 if the block only appears as a whole.
    func partCount(of block: Block) -> Int
    /// The block with only one of its parts, in the same place as in the whole block.
    func view(for block: Block, part: Int) -> AnyView
    /// The later block's properties on their way from the earlier one in a magic move. nil if they cannot change
    /// gradually; then one block fades into the other.
    func blend(_ earlier: Block, _ later: Block, _ progress: Double) -> PropertyValues?

    // MARK: In the editor

    /// The preset that describes a block best.
    func preset(for block: Block) -> BlockPreset
    /// The block's name in the list of blocks.
    func summary(of block: Block, in project: ProjectModel) -> String
    /// Everything below position and size.
    func inspector(_ context: BlockInspectorContext) -> AnyView
    /// Blocks that can be invisible in the editor get a dashed outline.
    var hasDashedOutline: Bool { get }
    /// Smallest width and height in slide pixels.
    var minimumSize: Double { get }
    /// Corners keep the proportions when resizing, and ⇧ turns that off; other types do it the other way round.
    var keepsProportions: Bool { get }
    /// Where a click counts, in slide pixels relative to the block; nil is the whole frame.
    func outline(of block: Block) -> Path?
    /// Own handles instead of the eight around the frame.
    func handles(of block: Block) -> [BlockHandle]?
    /// What a double click or ↩ starts; nil if the type has no editing on the slide.
    func editMode(for block: Block, _ context: BlockEditContext) -> (any BlockEditMode)?
    /// Starts editing right after the block was added.
    var editsNewBlocks: Bool { get }
    /// Gives a new block the place that was drawn with the mouse, from corner to corner in percent of the slide.
    func place(_ block: inout Block, from start: CGPoint, to end: CGPoint)
    /// Colors for a new block on a light slide.
    func adaptToLightBackground(_ block: inout Block)
    /// Called after every change of a block, for values that follow from others. `old` is nil for a new block.
    func update(_ block: inout Block, since old: Block?)

    // MARK: Files, pasting and dropping

    /// Files that become blocks of this type.
    var fileTypes: [UTType] { get }
    func content(ofFile url: URL) -> BlockContent?
    /// Blocks from what another app put on the pasteboard.
    func contents(of pasteboard: NSPasteboard) -> [BlockContent]
    /// The block with other content, e.g. another picture.
    func replaceContent(of block: inout Block, with content: BlockContent)
    /// For pasting into other apps.
    func plainText(of block: Block) -> String?

    // MARK: While presenting

    /// Called before the block's slide is shown.
    func prepare(_ block: Block, media: [String: Data])
    /// Timers whose keys work while the block's slide is shown.
    func controlledTimers(of block: Block) -> Set<String>

    // MARK: Checks, AI apps and Figma

    /// Mistakes beyond those that follow from `properties`.
    func check(_ block: Block, _ check: inout BlockCheck)
    /// The height in percent of the slide for a block that was described without one; nil keeps the usual one.
    func naturalHeight(of block: Block, media: [String: Data]) -> Double?
    /// <kind> in the Figma layer names "cuedeck/<kind>/<label>".
    var figmaKinds: [String] { get }
    /// Connects a new block with what the label names. Returns what is wrong with the label.
    func connect(_ block: inout Block, toFigmaLabel label: String, in project: inout ProjectModel) -> String?
}

extension BlockDefinition {
    func partCount(of block: Block) -> Int { 1 }
    func view(for block: Block, part: Int) -> AnyView { view(for: block) }
    func blend(_ earlier: Block, _ later: Block, _ progress: Double) -> PropertyValues? {
        properties.blend(earlier.properties, later.properties, progress)
    }
    func preset(for block: Block) -> BlockPreset { presets[0] }
    func summary(of block: Block, in project: ProjectModel) -> String { preset(for: block).title }
    func inspector(_ context: BlockInspectorContext) -> AnyView {
        AnyView(PropertySections(title: preset(for: context.block).title, properties: properties, context: context))
    }
    var hasDashedOutline: Bool { false }
    var minimumSize: Double { 1 }
    var keepsProportions: Bool { false }
    func outline(of block: Block) -> Path? { nil }
    func handles(of block: Block) -> [BlockHandle]? { nil }
    func editMode(for block: Block, _ context: BlockEditContext) -> (any BlockEditMode)? { nil }
    var editsNewBlocks: Bool { false }
    func place(_ block: inout Block, from start: CGPoint, to end: CGPoint) {
        block.frame = BlockFrame(
            x: min(start.x, end.x), y: min(start.y, end.y), w: abs(end.x - start.x), h: abs(end.y - start.y))
    }
    func adaptToLightBackground(_ block: inout Block) {}
    func update(_ block: inout Block, since old: Block?) {}
    var fileTypes: [UTType] { [] }
    func content(ofFile url: URL) -> BlockContent? { nil }
    func contents(of pasteboard: NSPasteboard) -> [BlockContent] { [] }
    func replaceContent(of block: inout Block, with content: BlockContent) {}
    func plainText(of block: Block) -> String? { nil }
    func prepare(_ block: Block, media: [String: Data]) {}
    func controlledTimers(of block: Block) -> Set<String> { [] }
    func check(_ block: Block, _ check: inout BlockCheck) {}
    func naturalHeight(of block: Block, media: [String: Data]) -> Double? { nil }
    var figmaKinds: [String] { [] }
    func connect(_ block: inout Block, toFigmaLabel label: String, in project: inout ProjectModel) -> String? { nil }
}

/// One way to create a block, e.g. "Pfeil" for a line with an arrow head.
struct BlockPreset: Identifiable {
    /// Presets that share a button in the floating bar.
    enum Group: CaseIterable {
        case text, shape, media, live, other

        var title: String {
            switch self {
            case .text: "Text"
            case .shape: "Formen"
            case .media: "Medien"
            case .live: "Live"
            case .other: "Weitere"
            }
        }
    }

    /// Unique among the presets of all types.
    let id: String
    let title: String
    let systemImage: String
    /// Size in slide pixels when placed with a click.
    let size: CGSize
    var group = Group.other
    /// Picks the tool while the slide has the keyboard focus.
    var key: ToolKey?
    /// Other words that the search finds it by.
    var keywords = ""
    /// Created from a file that the user picks.
    var needsFile = false
    /// Sets the properties. May add a timer or source slot to the project, so a new block works at once.
    var configure: (inout Block, inout ProjectModel) -> Void = { _, _ in }
}

/// A new block with the files it needs. Its position does not count yet.
struct BlockContent {
    var block: Block
    var media: [String: Data] = [:]
}

/// A point of a block that can be dragged, in percent of the slide.
struct BlockHandle: Identifiable {
    let id: Int
    let position: CGPoint
    /// The point that stays; with ⇧ the line from there runs in steps of 45 degrees.
    let anchor: CGPoint
    let move: (Block, CGPoint) -> Block
}
