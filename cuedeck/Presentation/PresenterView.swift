import SwiftUI

/// Large current slide, small next slide, notes, clock, elapsed time, slide counter and live status.
struct PresenterView: View {
    let controller: PresentationController
    let perform: (PresentationAction) -> Void

    var body: some View {
        VStack(spacing: 16) {
            HStack(alignment: .top, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Aktuelle Folie").font(.headline)
                        Spacer()
                        if let date = controller.advancesAt {
                            Text("Weiter automatisch in \(date, style: .timer)")
                                .monospacedDigit()
                        }
                        if controller.motion.timeline.clicks > 0 {
                            Text("Schritt \(controller.motion.position.step) von \(controller.motion.timeline.clicks)")
                                .monospacedDigit()
                        }
                    }
                    .foregroundStyle(.secondary)
                    SceneStage(images: controller.images, scene: controller.scene, change: controller.change)
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)

                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(controller.upcoming.isSameSlide ? "Nächster Schritt" : "Nächste Folie").font(.headline)
                            .foregroundStyle(.secondary)
                        SceneStage(images: controller.images, scene: controller.upcoming.scene)
                            .overlay {
                                if controller.upcoming.scene == nil {
                                    Text("Ende der Präsentation").foregroundStyle(.secondary)
                                }
                            }
                    }

                    Text("\(controller.index + 1) / \(controller.count)")
                        .font(.system(size: 44, weight: .semibold))
                        .monospacedDigit()

                    if !controller.digitBuffer.isEmpty {
                        Text("Gehe zu Folie \(controller.digitBuffer) ↩")
                            .font(.title2)
                            .foregroundStyle(.tint)
                    }

                    LivePanel(timers: controller.timers, sources: controller.sources)

                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        VStack(alignment: .leading, spacing: 8) {
                            LabeledContent("Uhrzeit") {
                                Text(context.date, format: .dateTime.hour().minute().second())
                            }
                            LabeledContent("Verstrichen") {
                                Text(Self.elapsed(from: controller.startDate, to: context.date))
                            }
                        }
                        .font(.title2)
                        .monospacedDigit()
                    }
                }
                .frame(width: 340)
            }
            .frame(maxHeight: .infinity, alignment: .top)

            VStack(alignment: .leading, spacing: 6) {
                Text("Notizen").font(.headline).foregroundStyle(.secondary)
                ScrollView {
                    Text(notesText)
                        .font(.title2)
                        .foregroundStyle(controller.current?.notes.isEmpty == false ? .primary : .secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.disabled)
                }
                .padding(12)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
            }
            .frame(height: 200)

            HStack(spacing: 12) {
                Button("Bildschirme tauschen\(keyHint(.swapScreens))") { perform(.swapScreens) }
                    .disabled(controller.screenCount < 2)
                Button(projectorButtonTitle) { perform(.toggleProjector) }
                if !controller.timers.timers.isEmpty {
                    Button("Ergebnisse zurücksetzen …") { perform(.resetResults) }
                }
                Spacer()
                Text("← → blättern · Nummer + ↩ springen")
                    .foregroundStyle(.secondary)
                Button("Beenden\(keyHint(.end))") { perform(.escape) }
            }
            .focusable(false)
        }
        .padding(20)
        .environment(\.blockContext, controller.blockContext)
        .preferredColorScheme(.dark)
        .background(Color(white: 0.08))
    }

    /// Notes from Figma mark bold and italic text as Markdown.
    private var notesText: AttributedString {
        let notes = controller.current?.notes ?? ""
        guard !notes.isEmpty else { return "Keine Notizen zu dieser Folie." }
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: notes, options: options)) ?? AttributedString(notes)
    }

    private var projectorButtonTitle: String {
        let hint = keyHint(.toggleProjector)
        if controller.screenCount < 2 {
            return (controller.projectorVisible ? "Beamer ausblenden" : "Beamer einblenden") + hint
        }
        return (controller.blackout ? "Beamer wieder zeigen" : "Beamer schwarz") + hint
    }

    /// " (B)" with the first key assigned in the settings, or nothing if the action has no key.
    private func keyHint(_ action: GlobalAction) -> String {
        KeyBindingStore.shared.bindings[action].first.map { " (\(PresentationKey.displayName($0)))" } ?? ""
    }

    static func elapsed(from start: Date, to now: Date) -> String {
        let total = max(Int(now.timeIntervalSince(start)), 0)
        let hours = total / 3600
        let minutes = total / 60 % 60
        let seconds = total % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, seconds)
            : String(format: "%02d:%02d", minutes, seconds)
    }
}
