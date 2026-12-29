import SwiftUI

/// Step 3 of sign-in. Two cases:
/// - `.create`: first sign-in (the account has no passkey yet). The email code already gave a
///   session; it is only stored once the passkey is saved on the server.
/// - `.signIn`: the account has a passkey. The email code gave no session; the passkey finishes sign-in.
struct PasskeyStepView: View {
    enum Mode: Hashable {
        case create(tokens: AuthTokens)
        case signIn(PasskeySignInChallenge)
    }

    let email: String
    let mode: Mode
    var onSignedIn: (AuthTokens) -> Void
    var onRestart: () -> Void
    /// Signed in with a recovery code instead: the account now needs a new passkey.
    var onRecovered: (AuthTokens) -> Void

    @Environment(AuthSession.self) private var session
    @State private var authenticator = PasskeyAuthenticator()
    @State private var isWorking = false
    @State private var errorMessage: String?
    @State private var mustRestart = false
    @State private var askingRecoveryCode = false
    @State private var recoveryCode = ""

    var body: some View {
        ZStack {
            Brand.background.ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer()

                Image(systemName: "person.badge.key.fill")
                    .font(.system(size: 44, weight: .semibold))
                    .foregroundStyle(Brand.onTonal)
                    .frame(width: 104, height: 104)
                    .background(Brand.tonal, in: Circle())
                    .accessibilityHidden(true)

                Text(title)
                    .font(Typo.title2)
                    .foregroundStyle(Brand.textPrimary)
                    .multilineTextAlignment(.center)
                    .padding(.top, Spacing.xxl)

                Text(message)
                    .font(Typo.footnote)
                    .foregroundStyle(Brand.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.top, Spacing.xs)

                Text(email)
                    .font(Typo.footnote.weight(.semibold))
                    .foregroundStyle(Brand.textPrimary)
                    .padding(.top, Spacing.m)

                if let errorMessage {
                    Text(errorMessage)
                        .font(Typo.footnote)
                        .foregroundStyle(Brand.danger)
                        .multilineTextAlignment(.center)
                        .padding(.top, Spacing.l)
                }

                Spacer()
                Spacer()

                if mustRestart {
                    PillButton(title: "Start again", action: onRestart)
                } else {
                    PillButton(title: buttonTitle, systemImage: "person.badge.key",
                               isLoading: isWorking, action: run)
                }
                if case .signIn(let challenge) = mode, !mustRestart {
                    Button("Lost your passkey? Use a recovery code") { askingRecoveryCode = true }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Brand.interactive)
                        .padding(.top, Spacing.m)
                        .disabled(isWorking)
                        .alert("Recovery code", isPresented: $askingRecoveryCode) {
                            TextField("XXXXX-XXXXX", text: $recoveryCode)
                                .textInputAutocapitalization(.characters)
                                .autocorrectionDisabled()
                            Button("Cancel", role: .cancel) { recoveryCode = "" }
                            Button("Sign In") { recover(challenge) }
                        } message: {
                            Text("Each code works once. Payments wait 24 hours after you use one.")
                        }
                }
                #if DEBUG || PASSKEY_OPTIONAL
                if case .create(let tokens) = mode, errorMessage != nil {
                    // Development and test builds only (PASSKEY_OPTIONAL: the unsigned CI .ipa, installed with a
                    // free Apple ID, which can't have the associated domain, so iOS can't create the passkey).
                    // App Store builds have no way past this step.
                    Button(skipTitle) { onSignedIn(tokens) }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Brand.textSecondary)
                        .padding(.top, Spacing.m)
                }
                #endif
            }
            .padding(.horizontal, Spacing.screen)
            .padding(.bottom, Spacing.s)
        }
        .navigationBarBackButtonHidden()
        .toolbar(.hidden, for: .navigationBar)
    }

    private var title: String {
        switch mode {
        case .create: "Create your passkey"
        case .signIn: "Confirm with your passkey"
        }
    }

    private var message: String {
        switch mode {
        case .create:
            "From now on you sign in with your email code and this passkey. It stays on your device, protected by Face ID."
        case .signIn:
            "Your email code is correct. Use your passkey to finish signing in."
        }
    }

    #if DEBUG
    private let skipTitle = "Skip (development build)"
    #else
    private let skipTitle = "Skip for now (test build)"
    #endif

    private var buttonTitle: String {
        switch mode {
        case .create: "Create passkey"
        case .signIn: "Use passkey"
        }
    }

    private func recover(_ challenge: PasskeySignInChallenge) {
        let code = recoveryCode.trimmingCharacters(in: .whitespacesAndNewlines)
        recoveryCode = ""
        guard !isWorking, !code.isEmpty else { return }
        isWorking = true
        errorMessage = nil
        Task {
            defer { isWorking = false }
            do {
                onRecovered(try await session.service.signIn(withRecoveryCode: code, ticket: challenge.ticket))
            } catch {
                show(error)
            }
        }
    }

    private func show(_ error: any Error) {
        UINotificationFeedbackGenerator().notificationOccurred(.error)
        errorMessage = (error as? LocalizedError)?.errorDescription ?? EmailAuthError.server.errorDescription
        // The sign-in ticket is single use and burns after 3 wrong answers or 5 minutes.
        if case .signIn = mode,
           let auth = error as? EmailAuthError, [.passkeyExpired, .tooManyAttempts].contains(auth) {
            mustRestart = true
        }
    }

    private func run() {
        guard !isWorking else { return }
        isWorking = true
        errorMessage = nil
        Task {
            defer { isWorking = false }
            do {
                switch mode {
                case .create(let tokens):
                    let challenge = try await session.service.passkeyRegistrationOptions(accessToken: tokens.accessToken)
                    let passkey = try await authenticator.register(challenge)
                    try await session.service.registerPasskey(passkey, ceremonyId: challenge.ceremonyId,
                                                              accessToken: tokens.accessToken)
                    onSignedIn(tokens)
                case .signIn(let challenge):
                    let assertion = try await authenticator.signIn(challenge)
                    let tokens = try await session.service.signIn(with: assertion, ticket: challenge.ticket)
                    onSignedIn(tokens)
                }
            } catch let error as PasskeyError where error == .cancelled {
                errorMessage = nil
            } catch {
                show(error)
            }
        }
    }
}
