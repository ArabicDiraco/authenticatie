import SwiftUI

/// First screen: clean white, the AUTHENTIC mark in the middle, one "Sign in" button.
/// Sign-in is email → email code → passkey; there is no password.
struct WelcomeView: View {
    var onSignIn: () -> Void

    var body: some View {
        ZStack {
            Brand.background.ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer()

                BrandLogo(size: 88)

                Text("Your secure sign-in for Diraco")
                    .font(Typo.footnote)
                    .foregroundStyle(Brand.textSecondary)
                    .padding(.top, Spacing.m)

                Spacer()

                PillButton(title: "Sign in", action: onSignIn)

                Text(legalText)
                    .font(.caption)
                    .foregroundStyle(Brand.textSecondary)
                    .multilineTextAlignment(.center)
                    .tint(Brand.textPrimary)
                    .padding(.top, Spacing.l)
                    .padding(.horizontal, Spacing.l)
            }
            .padding(.horizontal, Spacing.screen)
            .padding(.bottom, Spacing.s)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    /// The terms and privacy pages must be published on authic.org before release (RELEASE_CHECKLIST).
    private var legalText: AttributedString {
        var text = AttributedString("By signing in, you accept our ")
        var terms = AttributedString("Terms of Use")
        terms.link = URL(string: "https://authic.org/terms")
        terms.font = .caption.weight(.semibold)
        var privacy = AttributedString("Privacy Policy")
        privacy.link = URL(string: "https://authic.org/privacy")
        privacy.font = .caption.weight(.semibold)
        text += terms
        text += AttributedString(" and ")
        text += privacy
        text += AttributedString(".")
        return text
    }
}

#Preview {
    WelcomeView {}
}
