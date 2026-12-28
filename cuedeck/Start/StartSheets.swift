import SwiftUI

/// Closes itself once the user is signed in.
struct SignInSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            SignInView()
            CancelRow()
        }
        .frame(width: 400, height: 280)
        .onChange(of: AccountStore.shared.email) { _, email in
            if email != nil { dismiss() }
        }
    }
}

/// Asks for a shared link, after signing in if needed.
struct LinkSheet: View {
    let onOpen: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var link = ""

    var body: some View {
        if AccountStore.shared.email == nil {
            VStack(spacing: 0) {
                Text("Zum Öffnen eines Links brauchst du ein Konto.").padding(.top, 20)
                SignInView()
                CancelRow()
            }
            .frame(width: 400, height: 320)
        } else {
            VStack(alignment: .leading, spacing: 16) {
                Text("Geteilten Link öffnen").font(.headline)
                TextField("Link einfügen", text: $link).onSubmit(open)
                HStack {
                    Spacer()
                    Button("Abbrechen", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                    Button("Öffnen", action: open).keyboardShortcut(.defaultAction).disabled(link.isEmpty)
                }
            }
            .padding(20)
            .frame(width: 420)
        }
    }

    private func open() {
        guard !link.isEmpty else { return }
        dismiss()
        onOpen(link)
    }
}

private struct CancelRow: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        HStack {
            Spacer()
            Button("Abbrechen", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
        }
        .padding([.horizontal, .bottom], 20)
    }
}
