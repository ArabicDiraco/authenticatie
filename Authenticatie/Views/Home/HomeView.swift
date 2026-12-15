import SwiftUI

/// Home (dashboard), laid out as in the design: identity status, security health, connected
/// accounts, recent activity and trusted devices, each a white card with a chevron.
/// Everything shown is real: local state from this device, or data from the AUTHENTIC server.
struct HomeView: View {
    @Binding var selection: RootTabView.Tab

    @Environment(AuthSession.self) private var session
    @Environment(AccountStore.self) private var store
    @Environment(AppLock.self) private var lock

    @State private var activity: [ActivityEvent] = []
    @State private var devices: [DeviceSession] = []
    @State private var verification: IdentityVerification?
    @State private var loadError: String?
    @State private var showingScanner = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.s) {
                    header
                    identityCard
                    securityHealthCard
                    connectedAccountsCard
                    recentActivityCard
                    trustedDevicesCard
                }
                .padding(.horizontal, Spacing.m)
                .padding(.bottom, Spacing.xxl)
            }
            .background(Brand.groupedBackground.ignoresSafeArea())
            .refreshable { await load() }
            .task { await load() }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showingScanner) {
                // Login QR codes open the approval screen; 2FA setup codes are added as accounts.
                ScannerSheet { account in
                    store.add(account)
                    selection = .authenticator
                }
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack {
                Wordmark(height: 19)
                Spacer()
                Button {
                    showingScanner = true
                } label: {
                    Image(systemName: "qrcode.viewfinder")
                        .font(.system(size: 18, weight: .regular))
                        .foregroundStyle(Brand.textPrimary)
                        .frame(width: 34, height: 34)
                        .background(Brand.surface, in: Circle())
                        .overlay(Circle().strokeBorder(Brand.separator, lineWidth: 1))
                }
                .accessibilityLabel("Scan QR code to log in or add an account")
                Button {
                    selection = .profile
                } label: {
                    AvatarInitial(email: session.email, size: 34)
                }
                .accessibilityLabel("Profile")
            }
            .padding(.top, Spacing.xs)
            Text(greeting)
                .font(Typo.title2)
                .foregroundStyle(Brand.textPrimary)
        }
        .padding(.bottom, Spacing.xs)
    }

    // MARK: - Cards

    private var identityCard: some View {
        NavigationLink {
            IdentityVerificationView()
        } label: {
            HomeCard {
                HStack(alignment: .top, spacing: Spacing.s) {
                    Circle()
                        .fill(identity.color)
                        .frame(width: 10, height: 10)
                        .padding(.top, 5)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(identity.title)
                            .font(Typo.callout.weight(.semibold))
                            .foregroundStyle(Brand.textPrimary)
                        Text(identity.detail)
                            .font(Typo.footnote)
                            .foregroundStyle(Brand.textSecondary)
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var securityHealthCard: some View {
        NavigationLink {
            SecuritySettingsView()
        } label: {
            HomeCard(title: "Security Health") {
                HStack(spacing: Spacing.m) {
                    HealthRing(fraction: healthFraction)
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(checklist) { item in
                            HStack(spacing: Spacing.xs) {
                                Circle()
                                    .fill(item.isDone ? Brand.success : Brand.separator)
                                    .frame(width: 7, height: 7)
                                Text(item.title)
                                    .font(Typo.footnote)
                                    .foregroundStyle(item.isDone ? Brand.textSecondary : Brand.textPrimary)
                            }
                            .accessibilityElement(children: .combine)
                            .accessibilityValue(item.isDone ? "Done" : "Not done")
                        }
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var connectedAccountsCard: some View {
        Button {
            selection = .authenticator
        } label: {
            HomeCard(title: "Connected Accounts") {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    if store.accounts.isEmpty {
                        Text("No accounts yet. Add one in Authenticator.")
                            .font(Typo.footnote)
                            .foregroundStyle(Brand.textSecondary)
                    } else {
                        HStack(spacing: Spacing.xs) {
                            ForEach(store.accounts.prefix(6)) { account in
                                ServiceIcon(name: account.displayTitle, size: 30)
                            }
                        }
                        Text("\(store.accounts.count) account\(store.accounts.count == 1 ? "" : "s") linked")
                            .font(Typo.footnote)
                            .foregroundStyle(Brand.textSecondary)
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var recentActivityCard: some View {
        NavigationLink {
            SecurityLogView()
        } label: {
            HomeCard(title: "Recent Activity") {
                VStack(spacing: Spacing.s) {
                    if activity.isEmpty {
                        placeholder(loadError ?? "No activity yet.")
                    } else {
                        ForEach(activity.prefix(2)) { event in
                            HStack(spacing: Spacing.s) {
                                Image(systemName: event.systemImage)
                                    .font(.system(size: 14))
                                    .foregroundStyle(event.category == .alerts ? Brand.danger : Brand.textSecondary)
                                    .frame(width: 20)
                                Text(event.summary)
                                    .font(Typo.footnote)
                                    .foregroundStyle(Brand.textPrimary)
                                    .lineLimit(1)
                                Spacer(minLength: Spacing.xs)
                                Text(event.occurredAt.activityLabel)
                                    .font(Typo.caption.weight(.regular))
                                    .foregroundStyle(Brand.textSecondary)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var trustedDevicesCard: some View {
        NavigationLink {
            DevicesView()
        } label: {
            HomeCard(title: "Trusted Devices") {
                VStack(alignment: .leading, spacing: Spacing.s) {
                    if devices.isEmpty {
                        placeholder(loadError ?? "Only this device.")
                    } else {
                        ForEach(devices.prefix(2)) { device in
                            HStack(spacing: Spacing.s) {
                                Image(systemName: device.systemImage)
                                    .font(.system(size: 14))
                                    .foregroundStyle(Brand.textSecondary)
                                    .frame(width: 20)
                                Text(device.displayName + (device.current ? " (This device)" : ""))
                                    .font(Typo.footnote)
                                    .foregroundStyle(Brand.textPrimary)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                            }
                        }
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func placeholder(_ text: String) -> some View {
        Text(text)
            .font(Typo.footnote)
            .foregroundStyle(Brand.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Data

    private var greeting: String {
        switch Calendar.current.component(.hour, from: .now) {
        case 5..<12: "Good morning"
        case 12..<18: "Good afternoon"
        default: "Good evening"
        }
    }

    /// The identity card says exactly what the server reports; green only for a genuinely verified case.
    private var identity: (title: String, detail: String, color: Color) {
        guard let verification else {
            return ("Identity not verified", "Verify with your passport or ID card", Brand.textSecondary)
        }
        if verification.isVerified {
            return ("Identity Verified", (verification.document?.title ?? "Document") + " · All checks passed", Brand.success)
        }
        if verification.isRejected {
            return ("Identity not verified", "Verification was rejected · you can start again", Brand.danger)
        }
        return (verification.status == "manual_review" ? "Verification in review" : "Verification submitted",
                "Not verified yet · waiting for review", Brand.warning)
    }

    private var checklist: [HealthItem] {
        [
            HealthItem(title: lock.isEnabled && AppLock.canAuthenticate ? "Biometrics active" : "Turn on Face ID lock",
                       isDone: lock.isEnabled && AppLock.canAuthenticate),
            HealthItem(title: store.accounts.isEmpty ? "Add a two-factor account" : "Two-factor enabled",
                       isDone: !store.accounts.isEmpty),
            HealthItem(title: session.isSignedIn ? "Email verified" : "Verify your email", isDone: session.isSignedIn),
            HealthItem(title: verification?.isVerified == true ? "Identity verified" : "Verify your identity",
                       isDone: verification?.isVerified == true),
        ]
    }

    private var healthFraction: Double {
        Double(checklist.filter(\.isDone).count) / Double(checklist.count)
    }

    private func load() async {
        let api = AccountSecurityAPI(session: session)
        do {
            async let events = api.activity(limit: 10)
            async let sessions = api.devices()
            (activity, devices) = try await (events, sessions)
            verification = try? await api.currentVerification()
            loadError = nil
        } catch is AccountSecurityError {
            loadError = "Not connected to the AUTHENTIC server (development build)."
        } catch {
            loadError = (error as? LocalizedError)?.errorDescription ?? EmailAuthError.server.errorDescription
        }
    }
}

private struct HealthItem: Identifiable {
    let title: String
    let isDone: Bool
    var id: String { title }
}

/// White dashboard card: optional title, content, and a chevron at the top right.
struct HomeCard<Content: View>: View {
    var title: String?
    @ViewBuilder var content: () -> Content

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: Spacing.s) {
                if let title {
                    Text(title)
                        .font(Typo.callout.weight(.semibold))
                        .foregroundStyle(Brand.textPrimary)
                }
                content()
            }
            Spacer(minLength: Spacing.xs)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Brand.textSecondary.opacity(0.7))
                .padding(.top, 3)
                .accessibilityHidden(true)
        }
        .padding(Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
        .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }
}

/// Percentage ring for Security Health: the share of checks that are actually done.
struct HealthRing: View {
    let fraction: Double
    var size: CGFloat = 64

    var body: some View {
        ZStack {
            Circle().stroke(Brand.separator, lineWidth: 5)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(Brand.primary, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(Int((fraction * 100).rounded()))%")
                .font(Typo.callout.weight(.semibold).monospacedDigit())
                .foregroundStyle(Brand.textPrimary)
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Security health \(Int((fraction * 100).rounded())) percent")
    }
}

extension Date {
    /// "2m ago" within the hour, "10:24 AM" today, "Oct 14" before.
    var activityLabel: String {
        let seconds = Date.now.timeIntervalSince(self)
        if seconds < 60 { return "Just now" }
        if seconds < 3600 { return "\(Int(seconds / 60))m ago" }
        if Calendar.current.isDateInToday(self) { return formatted(date: .omitted, time: .shortened) }
        return formatted(.dateTime.month(.abbreviated).day())
    }
}
