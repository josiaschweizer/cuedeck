import SwiftUI

/// A text field that writes on Return or when it loses focus instead of on every keystroke, so typing a name is
/// one undo step.
struct CommitTextField: View {
    let title: String
    let text: String
    var prompt: String?
    let onCommit: (String) -> Void

    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField(title, text: $draft, prompt: prompt.map { Text($0) })
            .focused($focused)
            .onSubmit(commit)
            .onAppear { draft = text }
            .onChange(of: text) { _, newText in
                if !focused { draft = newText }
            }
            .onChange(of: focused) { _, isFocused in
                if !isFocused { commit() }
            }
            .onDisappear(perform: commit)
    }

    private func commit() {
        if draft != text { onCommit(draft) }
    }
}
