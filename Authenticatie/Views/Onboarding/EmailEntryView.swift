import SwiftUI

/// Screen 1: "Let's verify your email".
struct EmailEntryView: View {
    @Environment(AuthSession.self) private var session
    var onCodeSent: (String) -> Void

    @State private var email = ""
    @State private var prefersEmailContact = false
    @State private var isSending = false
    @State private var errorMessage: String?
    @FocusState private var isFocused: Bool

    private var trimmedEmail: String {
        email.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isValid: Bool { EmailValidator.isValid(trimmedEmail) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Let’s verify your email")
                .font(.system(size: 28, weight: .bold))
                .padding(.top, 24)

            Text("Your email")
                .font(.subheadline)
                .padding(.top, 28)
                .padding(.bottom, 8)

            TextField("", text: $email, prompt: Text("name@example.com"))
                .keyboardType(.emailAddress)
                .textContentType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.continue)
                .focused($isFocused)
                .onSubmit(sendCode)
                .padding(.horizontal, 16)
                .frame(height: 56)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(isFocused ? Color.brand : Color.secondary.opacity(0.25),
                                      lineWidth: isFocused ? 1.5 : 1)
                )
                .onChange(of: email) { errorMessage = nil }

            if let errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.circle")
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .padding(.top, 10)
            }

            Spacer()

            CheckboxRow(isOn: $prefersEmailContact,
                        label: "I prefer email as my primary form of feedback and contact")
                .padding(.bottom, 20)

            PillButton(title: "Continue", isEnabled: isValid, isLoading: isSending, action: sendCode)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 12)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { isFocused = true }
    }

    private func sendCode() {
        guard isValid, !isSending else { return }
        isSending = true
        errorMessage = nil
        let address = trimmedEmail
        Task {
            defer { isSending = false }
            do {
                try await session.service.sendCode(to: address, preferEmailContact: prefersEmailContact)
                onCodeSent(address)
            } catch {
                errorMessage = (error as? EmailAuthError)?.errorDescription ?? EmailAuthError.server.errorDescription
            }
        }
    }
}

#Preview {
    NavigationStack {
        EmailEntryView { _ in }
    }
    .environment(AuthSession())
}
