import SwiftUI

/// Email → code → verified → signed in.
struct OnboardingView: View {
    @Environment(AuthSession.self) private var session
    @State private var path: [Step] = []

    enum Step: Hashable {
        case code(email: String)
        case verified(email: String, tokens: AuthTokens)
    }

    var body: some View {
        NavigationStack(path: $path) {
            EmailEntryView { email in
                path.append(.code(email: email))
            }
            .navigationDestination(for: Step.self) { step in
                switch step {
                case .code(let email):
                    CodeEntryView(email: email) { tokens in
                        path.append(.verified(email: email, tokens: tokens))
                    }
                case .verified(let email, let tokens):
                    EmailVerifiedView {
                        session.signIn(email: email, tokens: tokens)
                    }
                }
            }
        }
        .tint(Brand.interactive)
    }
}

#Preview {
    OnboardingView()
        .environment(AuthSession())
}
