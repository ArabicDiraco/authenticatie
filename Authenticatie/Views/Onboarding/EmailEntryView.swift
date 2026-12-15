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
            Wordmark(height: 20)
                .padding(.top, Spacing.m)

            Text("Let’s verify your email")
                .font(Typo.title)
                .foregroundStyle(Brand.textPrimary)
                .padding(.top, Spacing.xxl)

            BrandTextField(label: "Your email", text: $email, prompt: "name@example.com",
                           focus: $isFocused, hasError: errorMessage != nil)
                .keyboardType(.emailAddress)
                .textContentType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.continue)
                .onSubmit(sendCode)
                .padding(.top, Spacing.xxl)
                .onChange(of: email) { errorMessage = nil }

            if let errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.circle")
                    .font(Typo.footnote)
                    .foregroundStyle(Brand.danger)
                    .padding(.top, Spacing.s)
            }

            Spacer()

            CheckboxRow(isOn: $prefersEmailContact,
                        label: "I prefer email as my primary form of feedback and contact")
                .padding(.bottom, Spacing.l)

            PillButton(title: "Continue", isEnabled: isValid, isLoading: isSending, action: sendCode)
        }
        .padding(.horizontal, Spacing.screen)
        .padding(.bottom, Spacing.s)
        .background(Brand.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            isFocused = true
            // Explain why the user is back here when the server ended the session.
            if errorMessage == nil, let reason = session.signedOutReason { errorMessage = reason }
        }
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
