import SwiftUI

/// Home: greeting, security checklist, connected accounts, recent activity, trusted devices.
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

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.xl) {
                    header
                    SecurityChecklistCard(items: checklist)
                    connectedAccounts
                    recentActivity
                    trustedDevices
                }
                .padding(.horizontal, Spacing.m)
                .padding(.bottom, Spacing.xxl)
            }
            .background(Brand.background.ignoresSafeArea())
            .refreshable { await load() }
            .task { await load() }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    // MARK: - Sections

    private var header: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Wordmark(height: 18)
                .padding(.top, Spacing.xs)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(greeting)
                    .font(Typo.largeTitle)
                    .foregroundStyle(Brand.textPrimary)
                if let email = session.email {
                    Text(email)
                        .font(Typo.callout)
                        .foregroundStyle(Brand.textSecondary)
                }
            }
        }
    }

    private var connectedAccounts: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SectionHeader(title: "Connected accounts", actionTitle: "See all") { selection = .authenticator }
            if store.accounts.isEmpty {
                EmptyCardRow(systemImage: "plus", text: "No accounts yet. Add one in Authenticator.")
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Spacing.m) {
                        ForEach(store.accounts) { account in
                            VStack(spacing: Spacing.xs) {
                                ServiceIcon(name: account.displayTitle, size: 52)
                                Text(account.displayTitle)
                                    .font(Typo.caption)
                                    .foregroundStyle(Brand.textPrimary)
                                    .lineLimit(1)
                            }
                            .frame(width: 72)
                        }
                    }
                }
            }
        }
    }

    private var recentActivity: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SectionHeader(title: "Recent activity", actionTitle: "See all") { selection = .profile }
            if let loadError, activity.isEmpty {
                EmptyCardRow(systemImage: "icloud.slash", text: loadError)
            } else if activity.isEmpty {
                EmptyCardRow(systemImage: "clock", text: "No activity yet.")
            } else {
                VStack(spacing: 0) {
                    ForEach(activity.prefix(3)) { event in
                        ActivityRow(event: event)
                        if event.id != activity.prefix(3).last?.id { Divider().overlay(Brand.separator) }
                    }
                }
                .padding(.horizontal, Spacing.m)
                .cardStyle()
            }
        }
    }

    private var trustedDevices: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SectionHeader(title: "Trusted devices", actionTitle: "Manage") { selection = .devices }
            if devices.isEmpty {
                EmptyCardRow(systemImage: "iphone", text: loadError ?? "Only this device.")
            } else {
                VStack(spacing: 0) {
                    ForEach(devices.prefix(2)) { device in
                        DeviceRow(device: device)
                        if device.id != devices.prefix(2).last?.id { Divider().overlay(Brand.separator) }
                    }
                }
                .padding(.horizontal, Spacing.m)
                .cardStyle()
            }
        }
    }

    // MARK: - Data

    private var greeting: String {
        switch Calendar.current.component(.hour, from: .now) {
        case 5..<12: "Good morning"
        case 12..<18: "Good afternoon"
        default: "Good evening"
        }
    }

    private var checklist: [SecurityChecklistCard.Item] {
        let count = store.accounts.count
        return [
            .init(title: "Email verified", detail: session.email ?? "", isDone: session.isSignedIn),
            .init(title: "Device passcode set",
                  detail: AppLock.canAuthenticate ? "Required for Face ID and app lock" : "Set a passcode in iOS Settings",
                  isDone: AppLock.canAuthenticate),
            .init(title: "App lock on",
                  detail: lock.isEnabled ? "Face ID or passcode opens AUTHENTIC" : "Turn on in Profile",
                  isDone: lock.isEnabled && AppLock.canAuthenticate),
            .init(title: "Two-step codes",
                  detail: count == 0 ? "Add your first account" : "\(count) account\(count == 1 ? "" : "s"), stored on this device only",
                  isDone: count > 0),
            .init(title: "Identity verification", detail: identityDetail, isDone: verification?.isVerified == true),
        ]
    }

    private var identityDetail: String {
        guard let verification else { return "Not started · in Profile" }
        if verification.isVerified { return "Verified" }
        if verification.isRejected { return "Not verified · you can start again" }
        return verification.status == "manual_review" ? "In review" : "Submitted, waiting for review"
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

/// "3 of 5 steps done" with a ring and the list of steps. Counts only checks that are actually true.
struct SecurityChecklistCard: View {
    struct Item: Identifiable {
        let title: String
        let detail: String
        let isDone: Bool
        var id: String { title }
    }

    let items: [Item]

    private var done: Int { items.filter(\.isDone).count }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack(spacing: Spacing.m) {
                ZStack {
                    Circle().stroke(Brand.separator, lineWidth: 6)
                    Circle()
                        .trim(from: 0, to: items.isEmpty ? 0 : CGFloat(done) / CGFloat(items.count))
                        .stroke(Brand.success, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("\(done)/\(items.count)")
                        .font(Typo.footnote.weight(.semibold).monospacedDigit())
                        .foregroundStyle(Brand.textPrimary)
                }
                .frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Security checklist")
                        .font(Typo.headline)
                        .foregroundStyle(Brand.textPrimary)
                    Text(done == items.count ? "Everything is set up" : "\(items.count - done) step\(items.count - done == 1 ? "" : "s") left")
                        .font(Typo.footnote)
                        .foregroundStyle(Brand.textSecondary)
                }
            }
            VStack(spacing: Spacing.xs) {
                ForEach(items) { item in
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
                        Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(item.isDone ? Brand.success : Brand.textSecondary)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.title)
                                .font(Typo.callout.weight(.medium))
                                .foregroundStyle(Brand.textPrimary)
                            Text(item.detail)
                                .font(Typo.footnote)
                                .foregroundStyle(Brand.textSecondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(item.isDone ? "Done" : "Not done")
                }
            }
        }
        .padding(Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }
}

/// Grey one-line placeholder card.
struct EmptyCardRow: View {
    let systemImage: String
    let text: String

    var body: some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: systemImage)
                .foregroundStyle(Brand.textSecondary)
            Text(text)
                .font(Typo.footnote)
                .foregroundStyle(Brand.textSecondary)
            Spacer(minLength: 0)
        }
        .padding(Spacing.m)
        .background(Brand.surfaceMuted, in: RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
    }
}

struct ActivityRow: View {
    let event: ActivityEvent

    var body: some View {
        InfoRow(systemImage: event.systemImage, tone: event.tone, title: event.title,
                subtitle: [event.occurredAt.formatted(.relative(presentation: .named)), event.currentSession ? "this device" : event.ip]
                    .compactMap { $0 }.joined(separator: " · "))
    }
}

struct DeviceRow: View {
    let device: DeviceSession

    var body: some View {
        InfoRow(systemImage: device.systemImage, title: device.displayName,
                subtitle: device.current ? "This device" : "Last active \(device.lastSeenAt.formatted(.relative(presentation: .named)))") {
            if device.current { StatusPill(text: "Current", kind: .secure) }
        }
    }
}
