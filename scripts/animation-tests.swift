import Foundation

// Checks `SlideTimeline` with the cases the web version is tested with. Run by test-animations.sh.

private struct Case: Decodable {
    struct Moment: Decodable {
        enum Time: Decodable {
            case seconds(Double)
            case end

            init(from decoder: Decoder) throws {
                let container = try decoder.singleValueContainer()
                self = (try? .seconds(container.decode(Double.self))) ?? .end
            }

            var value: Double { if case .seconds(let seconds) = self { seconds } else { .infinity } }
        }
        struct Reveal: Decodable {
            var edge: String
            var amount: Double
        }
        struct Look: Decodable {
            var isVisible: Bool?
            var opacity: Double?
            var dx: Double?
            var dy: Double?
            var scale: Double?
            var reveal: Reveal?
        }
        var group: Int
        var time: Time
        var dimming: Double?
        var blocks: [String: Look]
    }
    struct Press: Decodable {
        var press: String
        var at: Double
        var step: Int?
        var isRunning: Bool?
        var leaves: Bool?
    }
    var name: String
    var blocks: [Block]
    var parts: [String: Int]?
    var animations: [SlideAnimation]
    var clicks: Int
    var durations: [Double]
    var looks: [Moment]
    var presses: [Press]?
}

@main
struct AnimationTests {
    static func main() throws {
        let data = try Data(contentsOf: URL(filePath: CommandLine.arguments[1]))
        let cases = try JSONDecoder().decode([Case].self, from: data)
        var failures: [String] = []
        func check(_ isRight: Bool, _ message: String) { if !isRight { failures.append(message) } }
        func equal(_ value: Double, _ expected: Double?) -> Bool { expected.map { abs(value - $0) < 0.001 } ?? true }

        for test in cases {
            let timeline = SlideTimeline(test.animations, blocks: test.blocks) { test.parts?[$0.id] ?? 1 }
            check(timeline.clicks == test.clicks, "\(test.name): \(timeline.clicks) clicks")
            let durations = timeline.groups.indices.map(timeline.duration)
            check(
                durations.count == test.durations.count && zip(durations, test.durations).allSatisfy { equal($0, $1) },
                "\(test.name): durations \(durations)")
            for moment in test.looks {
                let looks = timeline.looks(in: moment.group, at: moment.time.value)
                check(equal(looks.dimming, moment.dimming), "\(test.name): dimming \(looks.dimming)")
                for (name, expected) in moment.blocks {
                    let parts = name.split(separator: "/")
                    let look = looks[String(parts[0]), parts.count > 1 ? Int(parts[1]) : nil]
                    check(
                        look.isVisible == expected.isVisible ?? look.isVisible && equal(look.opacity, expected.opacity)
                            && equal(look.dx, expected.dx) && equal(look.dy, expected.dy)
                            && equal(look.scale, expected.scale)
                            && (expected.reveal == nil
                                || look.reveal?.edge == expected.reveal?.edge
                                    && equal(look.reveal?.amount ?? -1, expected.reveal?.amount)),
                        "\(test.name): group \(moment.group), time \(moment.time.value), \(name): \(look)")
                }
            }
            var position = SlideTimeline.Position()
            for press in test.presses ?? [] {
                let new: SlideTimeline.Position? =
                    switch press.press {
                    case "start": timeline.start(at: press.at)
                    case "next": timeline.next(after: position, at: press.at)
                    default: timeline.previous(before: position)
                    }
                check((new == nil) == (press.leaves ?? false), "\(test.name): \(press.press) at \(press.at) leaves")
                guard let new else { continue }
                position = new
                check(
                    new.step == press.step && timeline.isRunning(new, at: press.at) == press.isRunning,
                    "\(test.name): \(press.press) at \(press.at): \(new)")
            }
        }

        var slide = Slide(id: "s")
        slide.animations = [
            ("a", "click"), ("b", "withPrevious"), ("a", "afterPrevious"), ("a", "click"), ("b", "click"),
        ]
        .map { element, trigger in
            var step = SlideAnimation(element: element)
            step.trigger = trigger
            return step
        }
        slide.removeAnimations { $0.element == "a" }
        check(slide.animations.map(\.trigger) == ["click", "click"], "Removing: \(slide.animations.map(\.trigger))")

        failures.forEach { print("FAILED \($0)") }
        print(failures.isEmpty ? "\(cases.count) cases passed" : "\(failures.count) checks failed")
        exit(failures.isEmpty ? 0 : 1)
    }
}
