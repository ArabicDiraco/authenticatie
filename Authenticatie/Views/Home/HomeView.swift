import SwiftUI

/// Home, laid out like the Diro app's home screen: a blue gradient header with the greeting, the
/// security score in place of the balance and two capsule actions; then a white rounded sheet with
/// round quick actions and the identity, accounts, activity and device sections.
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
    @State private var showingBrowser = false
    @State private var route: Route?

    private enum Route: Hashable { case devices, activity, security, identity, wallet }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    hero
                    VStack(alignment: .leading, spacing: Spacing.l) {
                        quickActions
                        identityCard
                        secureBrowserCard
                        section("Your accounts", action: "See all", perform: { selection = .authenticator }) {
                            connectedAccountsCard
                        }
                        section("Security checklist") { securityHealthCard }
                        section("Recent activity", action: "See all", perform: { route = .activity }) {
                            recentActivityCard
                        }
                        section("Trusted devices", action: "Manage", perform: { route = .devices }) {
                            trustedDevicesCard
                        }
                    }
                    .padding(.horizontal, Spacing.m)
                    .padding(.top, Spacing.l)
                    .padding(.bottom, Spacing.xxl)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Brand.groupedBackground,
                                in: UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28, style: .continuous))
                }
            }
            // The gradient sits behind the hero and also fills the overscroll area above it.
            .background(alignment: .top) {
                VStack(spacing: 0) {
                    LinearGradient(colors: Brand.heroGradient, startPoint: .top, endPoint: .bottom)
                        .frame(height: 520)
                    Brand.groupedBackground
                }
                .ignoresSafeArea()
            }
            .refreshable { await load() }
            .task { await load() }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(item: $route) { route in
                switch route {
                case .devices: DevicesView()
                case .activity: SecurityLogView()
                case .security: SecuritySettingsView()
                case .identity: IdentityVerificationView()
                case .wallet: WalletView()
                }
            }
            .sheet(isPresented: $showingScanner) {
                // Login QR codes open the approval screen; 2FA setup codes are added as accounts.
                ScannerSheet { account in
                    store.add(account)
                    selection = .authenticator
                }
            }
        }
    }

    // MARK: - Header (Diro hero)

    private var hero: some View {
        VStack(alignment: .leading, spacing: Spacing.l) {
            HStack(spacing: Spacing.s) {
                Button {
                    selection = .profile
                } label: {
                    AvatarInitial(email: session.email, size: 40)
                }
                .accessibilityLabel("Profile")
                VStack(alignment: .leading, spacing: 0) {
                    Text(greeting)
                        .font(Typo.footnote)
                        .foregroundStyle(.white.opacity(0.85))
                    Text("Welcome")
                        .font(Typo.headline)
                        .foregroundStyle(.white)
                }
                Spacer()
                Wordmark(variant: .onBrand, height: 14)
                    .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("Security score")
                    .font(Typo.footnote)
                    .foregroundStyle(.white.opacity(0.85))
                Text("\(Int((healthFraction * 100).rounded()))%")
                    .font(.system(size: 44, weight: .bold, design: .default).monospacedDigit())
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
                Text(heroChip)
                    .font(Typo.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.white.opacity(0.2), in: Capsule())
            }
            .accessibilityElement(children: .combine)

            HStack(spacing: Spacing.s) {
                heroPill("Scan QR", systemImage: "qrcode.viewfinder", fill: Brand.navy, text: .white) {
                    showingScanner = true
                }
                .accessibilityLabel("Scan QR code to log in or add an account")
                heroPill("Add account", systemImage: "plus", fill: Color(hex: 0xCAE3FD), text: Brand.navy) {
                    selection = .authenticator
                }
                Button {
                    route = .security
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Brand.navy)
                        .frame(width: 48, height: 48)
                        .background(Color.white, in: Circle())
                }
                .accessibilityLabel("Security settings")
            }
        }
        .padding(.horizontal, Spacing.m)
        .padding(.top, Spacing.s)
        .padding(.bottom, Spacing.xl + Spacing.s)
    }

    private func heroPill(_ title: String, systemImage: String, fill: Color, text: Color,
                          action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(Typo.callout.weight(.semibold))
                .foregroundStyle(text)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(fill, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private var heroChip: String {
        let count = store.accounts.count
        return count == 0 ? "No accounts protected yet" : "\(count) account\(count == 1 ? "" : "s") protected"
    }

    // MARK: - Quick actions (Diro round buttons)

    private var quickActions: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text("Quick actions")
                .font(Typo.headline)
                .foregroundStyle(Brand.textPrimary)
            HStack(alignment: .top, spacing: 0) {
                QuickAction(title: "Scan to\nlog in", systemImage: "qrcode.viewfinder") { showingScanner = true }
                QuickAction(title: "Codes", systemImage: "key") { selection = .authenticator }
                QuickAction(title: "Devices", systemImage: "iphone") { route = .devices }
                QuickAction(title: "EU Wallet", systemImage: "wallet.pass") { route = .wallet }
                QuickAction(title: "Identity", systemImage: "person.text.rectangle") { route = .identity }
            }
        }
    }

    private func section<Content: View>(_ title: String, action: String? = nil, perform: (() -> Void)? = nil,
                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SectionHeader(title: title, actionTitle: action, action: perform)
            content()
        }
    }

    // MARK: - Cards

    private var identityCard: some View {
        Button {
            route = .identity
        } label: {
            HomeCard(highlighted: true) {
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

    private var secureBrowserCard: some View {
        Button {
            showingBrowser = true
        } label: {
            HomeCard {
                HStack(spacing: Spacing.s) {
                    Image(systemName: "lock.shield")
                        .font(.system(size: 18))
                        .foregroundStyle(Brand.onTonal)
                        .frame(width: 40, height: 40)
                        .background(Brand.tonal, in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Secure Browser")
                            .font(Typo.callout.weight(.semibold))
                            .foregroundStyle(Brand.textPrimary)
                        Text("Sign in to DigiD and other government sites, privately")
                            .font(Typo.footnote)
                            .foregroundStyle(Brand.textSecondary)
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .fullScreenCover(isPresented: $showingBrowser) {
            SecureBrowserView()
        }
    }

    private var securityHealthCard: some View {
        Button {
            route = .security
        } label: {
            HomeCard {
                HStack(spacing: Spacing.m) {
                    HealthRing(fraction: healthFraction, size: 56)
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
            HomeCard {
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
        Button {
            route = .activity
        } label: {
            HomeCard {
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
        Button {
            route = .devices
        } label: {
            HomeCard {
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

/// Dashboard card in the Diro style: light-grey (or pale-blue highlight) fill, no border,
/// optional title, content, and a chevron at the top right.
struct HomeCard<Content: View>: View {
    var title: String?
    var highlighted = false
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
        .background(highlighted ? Brand.highlight : Brand.card,
                    in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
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
                .stroke(Brand.interactive, style: StrokeStyle(lineWidth: 5, lineCap: .round))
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

/// Round quick-action button with a caption underneath, as in Diro's "Quick actions" row.
struct QuickAction: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(Brand.primary)
                    .frame(width: 54, height: 54)
                    .background(Brand.card, in: Circle())
                Text(title)
                    .font(Typo.caption.weight(.regular))
                    .foregroundStyle(Brand.textPrimary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title.replacingOccurrences(of: "\n", with: " "))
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
