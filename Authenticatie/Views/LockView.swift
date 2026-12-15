import SwiftUI

/// Shown while the app is locked or in the app switcher, so no codes are visible.
struct LockView: View {
    @Environment(AppLock.self) private var lock

    var body: some View {
        ZStack {
            Brand.background.ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer()
                BrandLogo()
                if lock.isLocked {
                    Text("Locked")
                        .font(Typo.footnote)
                        .foregroundStyle(Brand.textSecondary)
                        .padding(.top, Spacing.s)
                }
                Spacer()

                if lock.isLocked {
                    PillButton(title: "Unlock", systemImage: "faceid",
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
