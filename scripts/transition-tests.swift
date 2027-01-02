import Foundation

// Checks `SlideChange` and `PropertyBlending` with the cases the web version is tested with. Run by
// test-animations.sh.

private struct Cases: Decodable {
    struct Pane: Decodable {
        var dx: Double?
        var dy: Double?
        var opacity: Double?
        var blockOpacity: Double?
        var visible: [Double]?
    }
    struct Moment: Decodable {
        var time: Double
        var progress: Double?
        var earlier: Pane?
        var later: Pane?
    }
    struct Change: Decodable {
        var name: String
        var transition: SlideTransition?
        var isBack: Bool?
        var fadeMs: Double
        var duration: Double
        var moments: [Moment]
    }
    struct Candidate: Decodable {
        var id: String
        var type: String
        var content: String?
    }
    struct Match: Decodable {
        var name: String
        var earlier: [Candidate]
        var later: [Candidate]
        var pairs: [[String]]
        var order: [String]
    }
    struct Blend: Decodable {
        var name: String
        var at: Double
        var earlier: Block
        var later: Block
        var result: [String: Double]
    }
    struct Description: Decodable {
        var name: String
        var kind: String
        var standard: JSONValue?
        var properties: [Description]?

        var property: PropertyDescription {
            let kind: PropertyDescription.Kind =
                switch self.kind {
                case "number": .number(0...1000, unit: "")
                case "color": .color
                case "area": .area
                case "font": .font
                case "group": .group((properties ?? []).map(\.property), isSection: false)
                default: .automatic
                }
            return PropertyDescription(name, nil, kind, standard: standard)
        }
    }
    struct Properties: Decodable {
        var name: String
        var at: Double
        var descriptions: [Description]
        var earlier: PropertyValues
        var later: PropertyValues
        var result: PropertyValues?
    }
    var changes: [Change]
    var matches: [Match]
    var blends: [Blend]
    var properties: [Properties]
}

@main
struct TransitionTests {
    static func main() throws {
        let data = try Data(contentsOf: URL(filePath: CommandLine.arguments[1]))
        let cases = try JSONDecoder().decode(Cases.self, from: data)
        var failures: [String] = []
        func check(_ isRight: Bool, _ message: String) { if !isRight { failures.append(message) } }
        func equal(_ value: Double, _ expected: Double?) -> Bool { expected.map { abs(value - $0) < 0.001 } ?? true }
        func equal(_ pane: SlideChange.Pane, _ expected: Cases.Pane?) -> Bool {
            let area = [pane.visible.x, pane.visible.y, pane.visible.w, pane.visible.h]
            return equal(pane.dx, expected?.dx) && equal(pane.dy, expected?.dy)
                && equal(pane.opacity, expected?.opacity) && equal(pane.blockOpacity, expected?.blockOpacity)
                && (expected?.visible.map { zip(area, $0).allSatisfy { equal($0, $1) } } ?? true)
        }

        for test in cases.changes {
            let change = SlideChange(test.transition, fadeMs: test.fadeMs, isBack: test.isBack ?? false)
            check(equal(change.duration, test.duration), "\(test.name): \(change.duration) s")
            for moment in test.moments {
                let progress = change.progress(at: moment.time)
                let (earlier, later) = change.panes(at: progress)
                check(
                    equal(progress, moment.progress) && equal(earlier, moment.earlier) && equal(later, moment.later),
                    "\(test.name) at \(moment.time): \(progress), \(earlier), \(later)")
            }
        }
        for test in cases.matches {
            func candidates(_ blocks: [Cases.Candidate]) -> [SlideChange.Candidate] {
                blocks.map { SlideChange.Candidate(id: $0.id, type: $0.type, content: $0.content) }
            }
            let pairs = SlideChange.pairs(earlier: candidates(test.earlier), later: candidates(test.later))
            check(pairs.map { [$0.earlier, $0.later] } == test.pairs, "\(test.name): \(pairs)")
            let order = SlideChange.order(earlier: test.earlier.map(\.id), later: test.later.map(\.id), pairs: pairs)
            let names = order.map { entry in
                switch entry {
                case .earlier(let id): "-\(id)"
                case .later(let id): "+\(id)"
                case .pair(let pair): "\(pair.earlier)=\(pair.later)"
                }
            }
            check(names == test.order, "\(test.name): \(names)")
        }
        for test in cases.blends {
            let block = SlideChange.blend(test.earlier, test.later, test.at)
            let values = [
                "x": block.x, "y": block.y, "w": block.w, "h": block.h, "rotation": block.rotation ?? 0,
                "opacity": block.opacity ?? 1,
            ]
            check(test.result.allSatisfy { equal(values[$0.key] ?? .nan, $0.value) }, "\(test.name): \(values)")
        }
        for test in cases.properties {
            let result = test.descriptions.map(\.property).blend(test.earlier, test.later, test.at)
            check(result == test.result, "\(test.name): \(String(describing: result))")
        }

        failures.forEach { print("FAILED \($0)") }
        let count = cases.changes.count + cases.matches.count + cases.blends.count + cases.properties.count
        print(failures.isEmpty ? "\(count) cases passed" : "\(failures.count) checks failed")
        exit(failures.isEmpty ? 0 : 1)
    }
}
