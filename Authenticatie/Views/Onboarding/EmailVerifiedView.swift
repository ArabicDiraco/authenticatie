import SwiftUI

/// Screen 3: "Email verified". Only reached after the server accepted the code.
struct EmailVerifiedView: View {
    var onContinue: () -> Void

    @State private var appeared = false

    var body: some View {
        ZStack {
            Brand.background.ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer()

                VerifiedBadge(size: 120)
                    .scaleEffect(appeared ? 1 : 0.4)
                    .opacity(appeared ? 1 : 0)

                Text("Email verified")
                    .font(Typo.title2)
                    .foregroundStyle(Brand.textPrimary)
                    .padding(.top, Spacing.xxxl)

                Text("Your email address has been verified successfully")
                    .font(Typo.footnote)
                    .foregroundStyle(Brand.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.top, Spacing.xs)

                Spacer()
                Spacer()

                PillButton(title: "Continue", action: onContinue)
            }
            .padding(.horizontal, Spacing.screen)
            .padding(.bottom, Spacing.s)
        }
        .navigationBarBackButtonHidden()
        .toolbar(.hidden, for: .navigationBar)
        .sensoryFeedback(.success, trigger: appeared)
        .onAppear {
            withAnimation(Motion.entrance.delay(0.1)) {
                appeared = true
            }
        }
    }
}

#Preview {
    EmailVerifiedView {}
}
