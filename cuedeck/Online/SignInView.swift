import SwiftUI

/// Signs in or creates an account with e-mail and password.
struct SignInView: View {
    @State private var email = ""
    @State private var password = ""
    @State private var isNew = false
    @State private var isBusy = false
    @State private var message = ""

    private var title: String { isNew ? "Konto erstellen" : "Anmelden" }
    private var isComplete: Bool {
        !email.isEmpty && password.count >= (isNew ? AccountStore.minimumPasswordLength : 1)
    }

    var body: some View {
        Form {
            Section {
                TextField("E-Mail", text: $email).textContentType(.username)
                SecureField("Passwort", text: $password).textContentType(isNew ? .newPassword : .password)
            } header: {
                Text(title)
            } footer: {
                if isNew { Text("Mindestens \(AccountStore.minimumPasswordLength) Zeichen") }
            }
            if !message.isEmpty { Text(message).foregroundStyle(.red) }
            HStack {
                Button(isNew ? "Ich habe schon ein Konto" : "Neues Konto erstellen") {
                    isNew.toggle()
                    message = ""
                }
                .buttonStyle(.link)
                Spacer()
                Button(title) { Task { await submit() } }
                    .keyboardShortcut(.defaultAction)
                    .disabled(isBusy || !isComplete)
            }
        }
        .formStyle(.grouped)
    }

    private func submit() async {
        isBusy = true
        message = ""
        defer { isBusy = false }
        do {
            let address = email.trimmingCharacters(in: .whitespaces)
            if isNew {
                guard try await !AccountStore.shared.signUp(email: address, password: password) else { return }
                message = "Fast fertig: Öffne den Link in der E-Mail und melde dich dann an."
                isNew = false
            } else {
                try await AccountStore.shared.signIn(email: address, password: password)
            }
        } catch {
            message = OnlineError.text(for: error)
        }
    }
}
