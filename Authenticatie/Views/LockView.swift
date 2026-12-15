import SwiftUI

/// Shown while the app is locked or in the app switcher, so no codes are visible.
/// Layout follows the "Security Verification" design. Unlocking is the system Face ID / Touch ID
/// sheet, which falls back to the device passcode by itself: AUTHENTIC has no passcode of its own,
/// so the design's six passcode boxes are deliberately not drawn.
struct LockView: View {
    @Environment(AppLock.self) private var lock

    var body: some View {
        ZStack {
            Brand.background.ignoresSafeArea()

            if lock.isLocked {
                locked
            } else {
                // App switcher snapshot: logo only.
                BrandLogo()
            }
        }
    }

    private var locked: some View {
        VStack(spacing: 0) {
            Text("Security Verification")
                .font(Typo.headline)
                .foregroundStyle(Brand.textPrimary)
                .padding(.vertical, Spacing.s)
            Rectangle().fill(Brand.separator).frame(height: 1)

            Spacer()
            Image(systemName: "faceid")
                .font(.system(size: 76, weight: .ultraLight))
                .foregroundStyle(Brand.primary)
                .symbolEffect(.pulse, isActive: lock.isAuthenticating)
                .accessibilityHidden(true)
            Text(lock.isAuthenticating ? "Checking it's you…" : "AUTHENTIC is locked")
                .font(Typo.title2)
                .foregroundStyle(Brand.textPrimary)
                .padding(.top, Spacing.l)
            Text("Use Face ID, Touch ID or your device passcode to see your codes.")
                .font(Typo.footnote)
                .foregroundStyle(Brand.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.top, Spacing.xs)
                .padding(.horizontal, Spacing.xxl)
            Spacer()

            PillButton(title: "Confirm Verification", isLoading: lock.isAuthenticating) {
                lock.unlock()
            }
            .padding(.horizontal, Spacing.screen)
            .padding(.bottom, Spacing.xl)
        }
    }
}
