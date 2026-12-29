import SwiftUI

/// "What's new": the changes in each version of the app, newest first. Opened from
/// Profile › About › Version. Add a `Release` at the top of `ReleaseNotes.all` with every
/// version bump (MARKETING_VERSION in the Xcode project).
struct WhatsNewView: View {
    let currentVersion: String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                ForEach(ReleaseNotes.all) { release in
                    GroupedSection(title(for: release), footer: release.date) {
                        VStack(alignment: .leading, spacing: Spacing.s) {
                            ForEach(release.changes, id: \.self) { change in
                                HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(Typo.footnote)
                                        .foregroundStyle(Brand.success)
                                        .accessibilityHidden(true)
                                    Text(change)
                                        .font(Typo.callout)
                                        .foregroundStyle(Brand.textPrimary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                        .padding(.vertical, Spacing.m)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(.horizontal, Spacing.m)
            .padding(.top, Spacing.m)
            .padding(.bottom, Spacing.xxl)
        }
        .background(Brand.groupedBackground.ignoresSafeArea())
        .navigationHeader("What's New", subtitle: "Version \(currentVersion)")
    }

    private func title(for release: Release) -> String {
        currentVersion.hasPrefix(release.version + " ") || currentVersion == release.version
            ? "Version \(release.version) · this version"
            : "Version \(release.version)"
    }
}

struct Release: Identifiable {
    let version: String
    let date: String
    let changes: [String]
    var id: String { version }
}

enum ReleaseNotes {
    static let all: [Release] = [
        Release(version: "1.1", date: "December 2026", changes: [
            "The AUTHENTIC logo on Home is readable again.",
            "Profile: add your name and date of birth, download your data, or delete your account.",
            "Trusted Devices: sign out all other devices at once, and see or remove approval keys.",
            "Security Settings: see, add and remove your passkeys.",
            "Recovery codes: a way back in when you lose every passkey.",
            "New app icon, and the name \"Authentic\" on your Home Screen.",
            "Home has a standard iOS navigation bar: the greeting shrinks into the bar as you scroll, and the bar stays in place.",
            "The tab bar always stays at full size.",
            "Every screen is hidden while your screen is recorded or mirrored.",
            "EU Wallet: fixed the \"invalid_client\" error when adding a Personal ID or driving licence from the EU test issuer.",
            "Sign-in codes arrive in a new email design, from a send-only address.",
            "Test builds: you can skip the passkey step when this installation can't create a passkey.",
            "Tap Version in Profile to see what's new.",
        ]),
        Release(version: "1.0", date: "December 2026", changes: [
            "Sign in with your email address and a 6-digit code, protected by a passkey.",
            "Authenticator: two-step codes for any service, kept in the iPhone's Keychain.",
            "Scan a site's Dot Code to log in, and approve sign-ins with Face ID.",
            "Verify your identity with your passport or ID card.",
            "EU Digital Identity Wallet (test environment).",
            "Secure Browser for DigiD and other government sites.",
            "Trusted devices, a security log and a security checklist.",
        ]),
    ]
}

#Preview {
    NavigationStack { WhatsNewView(currentVersion: "1.1 (2)") }
}
