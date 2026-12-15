import SwiftUI

/// Shown while the app is locked or in the app switcher: Deep Indigo with the logo.
struct LockView: View {
    @Environment(AppLock.self) private var lock

    var body: some View {
        ZStack {
            Brand.deepIndigo.ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer()
                BrandLogo()
                Text("Verificatie.nl")
                    .font(Typo.footnote)
                    .foregroundStyle(Brand.pureWhite.opacity(0.6))
                    .padding(.top, Spacing.xs)
                Spacer()

                if lock.isLocked {
                    PillButton(title: "Ontgrendelen", systemImage: "faceid",
                               isLoading: lock.isAuthenticating) {
                        lock.unlock()
                    }
                    .padding(.horizontal, Spacing.screen)
                    .padding(.bottom, Spacing.xl)
                }
            }
        }
    }
}
