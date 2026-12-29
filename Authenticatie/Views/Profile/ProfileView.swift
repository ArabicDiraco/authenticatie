import SwiftUI

/// Profile tab, laid out as the design's "Profile & Verification": account header with the real
/// identity status, verification documents, contact info, then links to security settings,
/// trusted devices and the security log. Nothing is shown that the app or server can't back up:
/// no phone number (none is collected), no "member since" (not known), no certificate download.
struct ProfileView: View {
    @Environment(AuthSession.self) private var session
    @State private var confirmingSignOut = false
    @State private var verification: IdentityVerification?

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    /// Status line under the name. Green "Identity Verified" only for a genuinely verified case.
    private var identityStatus: (text: String, state: CheckCaption.Status) {
        guard let verification else { return ("Identity not verified", .unavailable) }
        if verification.isVerified { return ("Identity Verified", .done) }
        if verification.isRejected { return ("Identity verification rejected", .failed) }
        return (verification.status == "manual_review" ? "Identity verification in review" : "Identity verification pending", .pending)
    }

    private var documentStatus: (text: String, state: CheckCaption.Status) {
        guard let verification else { return ("Not started", .unavailable) }
        if verification.isVerified { return ("Verified", .done) }
        if verification.isRejected { return ("Rejected", .failed) }
        return (verification.status == "manual_review" ? "In review" : "Pending review", .pending)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.l) {
                    header

                    GroupedSection("Verification Documents") {
                        NavigationLink {
                            IdentityVerificationView()
                                .concealedWhenCaptured()
                        } label: {
                            SettingsRow(systemImage: "person.text.rectangle",
                                        title: verification?.document?.title ?? "Identity Document",
                                        caption: CheckCaption(text: documentStatus.text, state: documentStatus.state),
                                        showsChevron: true)
                        }
                        .buttonStyle(.plain)
                        RowDivider()
                        SettingsRow(systemImage: "faceid", title: "Face Match & Biometrics",
                                    caption: CheckCaption(text: "Not available yet", state: .unavailable))
                    }

                    GroupedSection("EU Digital Identity Wallet") {
                        NavigationLink {
                            WalletView()
                                .concealedWhenCaptured()
                        } label: {
                            SettingsRow(systemImage: "wallet.pass", title: "EU Wallet",
                                        subtitle: "Personal ID, driving licence, sharing", showsChevron: true)
                        }
                        .buttonStyle(.plain)
                    }

                    GroupedSection("Personal Info") {
                        NavigationLink {
                            PersonalDetailsView()
                                .concealedWhenCaptured()
                        } label: {
                            SettingsRow(systemImage: "person", title: "Personal Details",
                                        subtitle: "Name and date of birth", showsChevron: true)
                        }
                        .buttonStyle(.plain)
                        RowDivider()
                        SettingsRow(systemImage: "envelope", title: "Email: \(maskedEmail)",
                                    caption: CheckCaption(text: "Verified", state: .done))
                    }

                    GroupedSection("Security") {
                        NavigationLink {
                            SecuritySettingsView()
                                .concealedWhenCaptured()
                        } label: {
                            SettingsRow(systemImage: "lock.shield", title: "Security Settings", showsChevron: true)
                        }
                        .buttonStyle(.plain)
                        RowDivider()
                        NavigationLink {
                            DevicesView()
                                .concealedWhenCaptured()
                        } label: {
                            SettingsRow(systemImage: "iphone", title: "Trusted Devices", showsChevron: true)
                        }
                        .buttonStyle(.plain)
                        RowDivider()
                        NavigationLink {
                            SecurityLogView()
                                .concealedWhenCaptured()
                        } label: {
                            SettingsRow(systemImage: "list.bullet.rectangle", title: "Security Log", showsChevron: true)
                        }
                        .buttonStyle(.plain)
                    }

                    GroupedSection("Privacy") {
                        NavigationLink {
                            PrivacyDataView()
                                .concealedWhenCaptured()
                        } label: {
                            SettingsRow(systemImage: "hand.raised", title: "Your Data",
                                        subtitle: "Download your data or delete your account", showsChevron: true)
                        }
                        .buttonStyle(.plain)
                    }

                    GroupedSection("About") {
                        SettingsRow(systemImage: "globe", title: "Website", value: "authic.org")
                        RowDivider()
                        NavigationLink {
                            WhatsNewView(currentVersion: version)
                                .concealedWhenCaptured()
                        } label: {
                            SettingsRow(systemImage: "info.circle", title: "Version", subtitle: "What's new",
                                        value: version, showsChevron: true)
                        }
                        .buttonStyle(.plain)
                        RowDivider()
                        NavigationLink {
                            LicensesView()
                        } label: {
                            SettingsRow(systemImage: "doc.text", title: "Open-Source Licences", showsChevron: true)
                        }
                        .buttonStyle(.plain)
                    }

                    PillButton(title: "Sign Out", style: .outline) { confirmingSignOut = true }
                }
                .padding(.horizontal, Spacing.m)
                .padding(.top, Spacing.m)
                .padding(.bottom, Spacing.xxl)
            }
            .background(Brand.groupedBackground.ignoresSafeArea())
            .navigationHeader("Profile & Verification")
            .task { verification = try? await AccountSecurityAPI(session: session).currentVerification() }
            .refreshable { verification = try? await AccountSecurityAPI(session: session).currentVerification() }
            .confirmationDialog("Sign out of AUTHENTIC?", isPresented: $confirmingSignOut, titleVisibility: .visible) {
                Button("Sign out", role: .destructive) { session.signOut() }
            } message: {
                Text("Your codes stay on this device.")
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack(spacing: Spacing.s) {
                AvatarInitial(email: session.email, size: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(session.email ?? "–")
                        .font(Typo.headline)
                        .foregroundStyle(Brand.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text("AUTHENTIC account")
                        .font(Typo.footnote)
                        .foregroundStyle(Brand.textSecondary)
                }
            }
            CheckCaption(text: identityStatus.text, state: identityStatus.state)
                .padding(.horizontal, Spacing.s)
                .padding(.vertical, Spacing.xs)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(identityStatus.state == .done ? Brand.successSoft : Brand.surfaceMuted,
                            in: RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
        }
        .padding(Spacing.m)
        .cardStyle()
    }

    /// "alex.v****@company.com": the address is already on screen in the header; the row shows it
    /// masked as in the design.
    private var maskedEmail: String {
        guard let email = session.email, let at = email.firstIndex(of: "@") else { return "–" }
        let local = email[..<at]
        let visible = local.prefix(min(6, max(1, local.count - 2)))
        return String(visible) + "****" + String(email[at...])
    }
}
