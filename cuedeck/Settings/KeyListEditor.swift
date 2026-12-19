import SwiftUI

/// The keys of one action as removable chips, plus "Taste drücken" to add one. Keys that another action also uses
/// are marked, with the other actions listed below.
struct KeyListEditor: View {
    let keys: [String]
    /// Titles of other actions using a key.
    var conflicts: (String) -> [String] = { _ in [] }
    let onChange: ([String]) -> Void

    @State private var recorderID = UUID()
    private var recorder: KeyRecorder { .shared }
    private var isRecording: Bool { recorder.activeID == recorderID }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            FlowLayout(spacing: 4) {
                ForEach(keys, id: \.self) { key in
                    chip(key)
                }
                Button(isRecording ? "Jetzt Taste drücken …" : "Taste drücken") { toggleRecording() }
                    .controlSize(.small)
                    .buttonStyle(.bordered)
                    .tint(isRecording ? .accentColor : nil)
                    .help(
                        isRecording
                            ? "Nächste Taste wird übernommen, auch Esc oder Leertaste. Nochmals klicken bricht ab."
                            : "Taste hinzufügen, z. B. vom Presenter")
            }
            ForEach(conflictLines, id: \.self) { line in
                Label(line, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .onDisappear {
            if isRecording { recorder.stop() }
        }
    }

    private var conflictLines: [String] {
        keys.compactMap { key in
            let others = conflicts(key)
            guard !others.isEmpty else { return nil }
            return "\(PresentationKey.displayName(key)) auch bei: \(others.joined(separator: ", "))"
        }
    }

    private func chip(_ key: String) -> some View {
        HStack(spacing: 3) {
            Text(PresentationKey.displayName(key))
                .font(.callout.monospaced())
            Button {
                onChange(keys.filter { $0 != key })
            } label: {
                Image(systemName: "xmark.circle.fill")
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("Taste entfernen")
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(
            conflicts(key).isEmpty ? Color.secondary.opacity(0.15) : Color.orange.opacity(0.25),
            in: RoundedRectangle(cornerRadius: 5))
    }

    private func toggleRecording() {
        if isRecording {
            recorder.stop()
            return
        }
        let current = keys
        recorder.start(id: recorderID) { name in
            let parsed = PresentationKey(parsing: name)
            guard !current.contains(where: { PresentationKey(parsing: $0) == parsed }) else { return }
            onChange(current + [name])
        }
    }
}
