//
//  PresenterView.swift
//  cuedeck
//
//  Referentenansicht: aktuelle Folie gross, nächste klein, Notizen, Uhrzeit, verstrichene Zeit, Zähler.
//

import SwiftUI

struct PresenterView: View {
    let controller: PresentationController
    let perform: (PresentationAction) -> Void

    var body: some View {
        VStack(spacing: 16) {
            HStack(alignment: .top, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Aktuelle Folie").font(.headline).foregroundStyle(.secondary)
                    SlideStage(images: controller.images, index: controller.index,
                               blocks: controller.current?.blocks ?? [])
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)

                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Nächste Folie").font(.headline).foregroundStyle(.secondary)
                        SlideStage(images: controller.images, index: controller.nextVisibleIndex,
                                   blocks: controller.nextSlide?.blocks ?? [])
                            .overlay {
                                if controller.nextSlide == nil {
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
                Button("Bildschirme tauschen (S)") { perform(.swapScreens) }
                    .disabled(controller.screenCount < 2)
                Button(beamerButtonTitle) { perform(.toggleBeamer) }
                Spacer()
                Text("← → blättern · Nummer + ↩ springen")
                    .foregroundStyle(.secondary)
                Button("Beenden (Esc)") { perform(.escape) }
            }
            .focusable(false)
        }
        .padding(20)
        .preferredColorScheme(.dark)
        .background(Color(white: 0.08))
    }

    private var notesText: String {
        let notes = controller.current?.notes ?? ""
        return notes.isEmpty ? "Keine Notizen zu dieser Folie." : notes
    }

    private var beamerButtonTitle: String {
        if controller.screenCount < 2 {
            return controller.beamerVisible ? "Beamer ausblenden (B)" : "Beamer einblenden (B)"
        }
        return controller.blackout ? "Beamer wieder zeigen (B)" : "Beamer schwarz (B)"
    }

    static func elapsed(from start: Date, to now: Date) -> String {
        let total = max(Int(now.timeIntervalSince(start)), 0)
        let h = total / 3600, m = total / 60 % 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }
}
