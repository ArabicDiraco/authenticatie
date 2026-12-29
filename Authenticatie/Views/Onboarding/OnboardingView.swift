import SwiftUI

/// Welcome → email → email code → passkey → signed in.
///
/// First sign-in creates a passkey. Once the account has one, the email code alone never signs in:
/// the server answers `passkey_required` and the passkey finishes the sign-in.
struct OnboardingView: View {
    @Environment(AuthSession.self) private var session
    @State private var path: [Step] = []

    enum Step: Hashable {
        case email
        case code(email: String)
        case passkey(email: String, mode: PasskeyStepView.Mode)
        /// Only the development stand-in (no server, so no passkeys) ends here.
        case verified(email: String, tokens: AuthTokens)
    }

    var body: some View {
        NavigationStack(path: $path) {
            WelcomeView {
                path.append(.email)
            }
            .navigationDestination(for: Step.self) { step in
                Group {
                switch step {
                case .email:
                    EmailEntryView { email in
                        path.append(.code(email: email))
                    }
                case .code(let email):
                    CodeEntryView(email: email) { result in
                        switch result {
                        case .signedIn(let tokens, passkeySetupRequired: true):
                            path.append(.passkey(email: email, mode: .create(tokens: tokens)))
                        case .signedIn(let tokens, passkeySetupRequired: false):
                            path.append(.verified(email: email, tokens: tokens))
                        case .passkeyRequired(let challenge):
                            path.append(.passkey(email: email, mode: .signIn(challenge)))
                        }
                    }
                case .passkey(let email, let mode):
                    PasskeyStepView(email: email, mode: mode) { tokens in
                        session.signIn(email: email, tokens: tokens)
                    } onRestart: {
                        path = [.email]
                    } onRecovered: { tokens in
                        // The code is used up: finish with a new passkey, without a way back to this step.
                        path = [.passkey(email: email, mode: .create(tokens: tokens))]
                    }
                case .verified(let email, let tokens):
                    EmailVerifiedView {
                        session.signIn(email: email, tokens: tokens)
                    }
                }
                }
                .concealedWhenCaptured()
            }
        }
        .tint(Brand.interactive)
    }
}

#Preview {
    OnboardingView()
        .environment(AuthSession())
}
