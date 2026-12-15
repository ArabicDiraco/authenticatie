import SwiftUI

/// Profile tab: account, verification status, security settings, security log, about, sign out.
/// Only settings that really exist are shown; nothing is a decorative toggle.
struct ProfileView: View {
    @Environment(AppLock.self) private var lock
    @Environment(AuthSession.self) private var session
    @State private var confirmingSignOut = false
    @State private var verification: IdentityVerification?

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    private var identitySubtitle: String {
        guard let verification else { return "Passport or ID card check" }
        return verification.document?.title ?? "Document check"
    }

    /// Shows "Verified" only when the server reports a verified case with every check passed.
    private var identityPill: (text: String, kind: StatusPill.Kind) {
        guard let verification else { return ("Not verified", .neutral) }
        if verification.isVerified { return ("Verified", .secure) }
        if verification.isRejected { return ("Rejected", .warning) }
        return (verification.status == "manual_review" ? "In review" : "Pending", .neutral)
    }

    private var initials: String {
        session.email?.first.map { String($0).uppercased() } ?? "?"
    }

    var body: some View {
        @Bindable var lock = lock

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.xl) {
                    // Account
                    HStack(spacing: Spacing.m) {
                        Text(initials)
                            .font(.system(size: 24, weight: .semibold, design: .rounded))
                            .foregroundStyle(Brand.textPrimary)
                            .frame(width: 60, height: 60)
                            .background(Brand.surfaceMuted, in: Circle())
                        VStack(alignment: .leading, spacing: Spacing.xxs) {
                            Text(session.email ?? "–")
                                .font(Typo.headline)
                                .foregroundStyle(Brand.textPrimary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            StatusPill(text: "Email verified", kind: .secure)
                        }
                    }

                    // Verification
                    group("Verification") {
                        InfoRow(systemImage: "envelope", tone: .success, title: "Email address",
                                subtitle: "Verified with a one-time code") {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Brand.success)
                        }
                        Divider().overlay(Brand.separator)
                        NavigationLink {
                            IdentityVerificationView()
                        } label: {
                            InfoRow(systemImage: "person.text.rectangle", tone: verification?.isVerified == true ? .success : .neutral,
                                    title: "Identity document", subtitle: identitySubtitle) {
                                HStack(spacing: Spacing.xs) {
                                    StatusPill(text: identityPill.text, kind: identityPill.kind)
                                    Image(systemName: "chevron.right")
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(Brand.textSecondary)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }

                    // Security
                    group("Security") {
                        InfoRow(systemImage: "faceid", title: "Face ID / passcode lock",
                                subtitle: AppLock.canAuthenticate ? "Ask every time AUTHENTIC opens" : "Set a device passcode first") {
                            Toggle("", isOn: $lock.isEnabled)
                                .labelsHidden()
                                .tint(Brand.success)
                                .disabled(!AppLock.canAuthenticate)
                        }
                        Divider().overlay(Brand.separator)
                        NavigationLink {
                            SecurityLogView()
                        } label: {
                            InfoRow(systemImage: "list.bullet.rectangle", title: "Security log",
                                    subtitle: "Sign-ins, removed devices and alerts") {
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(Brand.textSecondary)
                            }
                        }
                        .buttonStyle(.plain)
                        Divider().overlay(Brand.separator)
                        InfoRow(systemImage: "key", title: "Code storage",
                                subtitle: "On this device only, in the iOS Keychain. Never synced.")
                    }

                    // About
                    group("About") {
                        aboutRow("App", "AUTHENTIC")
                        Divider().overlay(Brand.separator)
                        aboutRow("Website", "authic.org")
                        Divider().overlay(Brand.separator)
                        aboutRow("Version", version)
                    }

                    PillButton(title: "Sign out", style: .secondary) { confirmingSignOut = true }
                }
                .padding(.horizontal, Spacing.m)
                .padding(.bottom, Spacing.xxl)
            }
            .background(Brand.background.ignoresSafeArea())
            .navigationTitle("Profile")
            .task { verification = try? await AccountSecurityAPI(session: session).currentVerification() }
            .confirmationDialog("Sign out of AUTHENTIC?", isPresented: $confirmingSignOut, titleVisibility: .visible) {
                Button("Sign out", role: .destructive) { session.signOut() }
            } message: {
                Text("Your codes stay on this device.")
            }
        }
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SectionHeader(title: title)
            VStack(spacing: 0, content: content)
                .padding(.horizontal, Spacing.m)
                .cardStyle()
        }
    }

    private func aboutRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).foregroundStyle(Brand.textSecondary)
            Spacer()
            Text(value).foregroundStyle(Brand.textPrimary)
        }
        .font(Typo.callout)
        .padding(.vertical, Spacing.s)
    }
}
