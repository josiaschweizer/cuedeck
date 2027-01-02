import Foundation

/// Order, alignment and spacing of the selected blocks.
enum BlockArrangement: String, CaseIterable, Identifiable {
    case toFront, forward, backward, toBack
    case left, centerX, right, top, centerY, bottom
    case spaceX, spaceY

    static let order: [Self] = [.toFront, .forward, .backward, .toBack]
    static let alignment: [Self] = [.left, .centerX, .right, .top, .centerY, .bottom]
    static let spacing: [Self] = [.spaceX, .spaceY]

    var id: Self { self }

    var title: String {
        switch self {
        case .toFront: "In den Vordergrund"
        case .forward: "Eine Ebene nach vorne"
        case .backward: "Eine Ebene nach hinten"
        case .toBack: "In den Hintergrund"
        case .left: "Links ausrichten"
        case .centerX: "Horizontal zentrieren"
        case .right: "Rechts ausrichten"
        case .top: "Oben ausrichten"
        case .centerY: "Vertikal zentrieren"
        case .bottom: "Unten ausrichten"
        case .spaceX: "Horizontal verteilen"
        case .spaceY: "Vertikal verteilen"
        }
    }

    var systemImage: String {
        switch self {
        case .toFront: "square.3.layers.3d.top.filled"
        case .forward: "square.2.layers.3d.top.filled"
        case .backward: "square.2.layers.3d.bottom.filled"
        case .toBack: "square.3.layers.3d.bottom.filled"
        case .left: "align.horizontal.left"
        case .centerX: "align.horizontal.center"
        case .right: "align.horizontal.right"
        case .top: "align.vertical.top"
        case .centerY: "align.vertical.center"
        case .bottom: "align.vertical.bottom"
        case .spaceX: "distribute.horizontal.center"
        case .spaceY: "distribute.vertical.center"
        }
    }

    /// Equal gaps need at least three blocks.
    var minimumCount: Int { Self.spacing.contains(self) ? 3 : 1 }

    func apply(to blocks: inout [Block], selected ids: Set<String>) {
        let isSelected = { (block: Block) in ids.contains(block.id) }
        switch self {
        case .toFront: blocks = blocks.filter { !isSelected($0) } + blocks.filter(isSelected)
        case .toBack: blocks = blocks.filter(isSelected) + blocks.filter { !isSelected($0) }
        case .forward:
            for index in blocks.indices.dropLast().reversed()
            where isSelected(blocks[index]) && !isSelected(blocks[index + 1]) {
                blocks.swapAt(index, index + 1)
            }
        case .backward:
            for index in blocks.indices.dropFirst() where isSelected(blocks[index]) && !isSelected(blocks[index - 1]) {
                blocks.swapAt(index, index - 1)
            }
        case .spaceX: Self.distribute(&blocks, ids, position: \.x, length: \.w)
        case .spaceY: Self.distribute(&blocks, ids, position: \.y, length: \.h)
        default: align(&blocks, ids)
        }
    }

    /// Several blocks align with each other, a single one with the slide.
    private func align(_ blocks: inout [Block], _ ids: Set<String>) {
        let frames = blocks.filter { ids.contains($0.id) }.map(\.frame)
        let target = frames.count > 1 ? BlockFrame(around: frames) : BlockFrame(x: 0, y: 0, w: 100, h: 100)
        guard let target else { return }
        for index in blocks.indices where ids.contains(blocks[index].id) {
            switch self {
            case .left: blocks[index].x = target.x
            case .centerX: blocks[index].x = target.midX - blocks[index].w / 2
            case .right: blocks[index].x = target.maxX - blocks[index].w
            case .top: blocks[index].y = target.y
            case .centerY: blocks[index].y = target.midY - blocks[index].h / 2
            case .bottom: blocks[index].y = target.maxY - blocks[index].h
            default: break
            }
        }
    }

    /// The outer blocks stay, the gaps between all become equal.
    private static func distribute(
        _ blocks: inout [Block], _ ids: Set<String>, position: WritableKeyPath<Block, Double>,
        length: KeyPath<Block, Double>
    ) {
        let order = blocks.indices.filter { ids.contains(blocks[$0].id) }
            .sorted {
                blocks[$0][keyPath: position] + blocks[$0][keyPath: length] / 2
                    < blocks[$1][keyPath: position] + blocks[$1][keyPath: length] / 2
            }
        guard order.count > 2, let first = order.first, let last = order.last else { return }
        let start = blocks[first][keyPath: position]
        let end = blocks[last][keyPath: position] + blocks[last][keyPath: length]
        let filled = order.reduce(0) { $0 + blocks[$1][keyPath: length] }
        let gap = (end - start - filled) / Double(order.count - 1)
        var next = start
        for index in order {
            blocks[index][keyPath: position] = next
            next += blocks[index][keyPath: length] + gap
        }
    }
}
