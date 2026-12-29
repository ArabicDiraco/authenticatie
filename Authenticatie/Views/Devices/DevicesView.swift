import SwiftUI

/// Trusted Devices (pushed from Profile and Home): every device signed in to this account,
/// from the server's session list. Revoking ends that session immediately.
struct DevicesView: View {
    @Environment(AuthSession.self) private var session

    @State private var devices: [DeviceSession] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var pendingRemoval: DeviceSession?
    @State private var removing: DeviceSession.ID?
    @State private var showingPairing = false
    @State private var confirmingSignOutOthers = false
    @State private var isSigningOutOthers = false
    @State private var keys: [ApprovalKey] = []
    @State private var pendingKeyRemoval: ApprovalKey?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.s) {
                if !devices.isEmpty {
                    Text("\(devices.count) Active Device\(devices.count == 1 ? "" : "s")")
                        .font(Typo.callout.weight(.medium))
                        .foregroundStyle(Brand.textPrimary)
                        .padding(.vertical, Spacing.xs)
                }

                if let errorMessage {
                    EmptyCardRow(systemImage: "exclamationmark.circle", text: errorMessage)
                } else if isLoading && devices.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(Spacing.xl)
                }

                ForEach(devices) { device in
                    deviceCard(device)
                }

                if devices.contains(where: { !$0.current }) {
                    PillButton(title: "Sign Out All Other Devices", style: .outline, isLoading: isSigningOutOthers) {
                        confirmingSignOutOthers = true
                    }
                }

                if !keys.isEmpty {
                    approvalKeys.padding(.top, Spacing.m)
                }
            }
            .padding(.horizontal, Spacing.m)
            .padding(.top, Spacing.s)
            .padding(.bottom, Spacing.xxl)
        }
        .background(Brand.groupedBackground.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) {
            PillButton(title: "Pair New Device", systemImage: "plus") { showingPairing = true }
                .padding(.horizontal, Spacing.m)
                .padding(.vertical, Spacing.s)
                .background(Brand.groupedBackground)
        }
        .navigationHeader("Trusted Devices", subtitle: "Manage your authenticated devices")
        .refreshable { await load() }
        .task { await load() }
        .sheet(isPresented: $showingPairing) { PairDeviceSheet(email: session.email) }
        .confirmationDialog("Sign out all other devices?", isPresented: $confirmingSignOutOthers, titleVisibility: .visible) {
            Button("Sign Out Other Devices", role: .destructive) { Task { await signOutOthers() } }
        } message: {
            Text("They are signed out immediately and can't approve logins any more. This device stays signed in.")
        }
        .confirmationDialog("Remove this approval key?",
                            isPresented: Binding(get: { pendingKeyRemoval != nil }, set: { if !$0 { pendingKeyRemoval = nil } }),
                            titleVisibility: .visible,
                            presenting: pendingKeyRemoval) { key in
            Button("Remove Key", role: .destructive) { Task { await remove(key) } }
        } message: { key in
            Text(key.thisSession
                 ? "This device sets up a new key at your next approval. Payments then wait 24 hours."
                 : "That device can't approve logins or payments with this key any more.")
        }
        .confirmationDialog(pendingRemoval.map { "Revoke access for \($0.displayName)?" } ?? "",
                            isPresented: Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }),
                            titleVisibility: .visible,
                            presenting: pendingRemoval) { device in
            Button(device.current ? "Sign out" : "Revoke Access", role: .destructive) {
                Task { await remove(device) }
            }
        } message: { device in
            Text(device.current
                 ? "You'll need to sign in again with your email. Your codes stay on this device."
                 : "That device is signed out immediately and needs your email to sign in again.")
        }
    }

    private func deviceCard(_ device: DeviceSession) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack(alignment: .top, spacing: Spacing.s) {
                Image(systemName: device.systemImage)
                    .font(.system(size: 22, weight: .light))
                    .foregroundStyle(Brand.textPrimary)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(device.current ? "This \(device.model)" : device.model)
                        .font(Typo.callout.weight(.semibold))
                        .foregroundStyle(Brand.textPrimary)
                    Text(device.current ? "This device · Active now" : "Signed in \(device.createdAt.formatted(date: .abbreviated, time: .omitted))")
                        .font(Typo.footnote)
                        .foregroundStyle(device.current ? Brand.successText : Brand.textSecondary)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                if let system = device.system {
                    Text(system)
                }
                Text("Last activity: \(device.current ? "Just now" : device.lastSeenAt.formatted(.relative(presentation: .named)))")
                if let ip = device.ip, !device.current {
                    Text("IP: \(ip)")
                }
            }
            .font(Typo.footnote)
            .foregroundStyle(Brand.textSecondary)

            if !device.current {
                Rectangle().fill(Brand.separator).frame(height: 1)
                Button {
                    pendingRemoval = device
                } label: {
                    ZStack {
                        Text("Revoke Access").opacity(removing == device.id ? 0 : 1)
                        if removing == device.id { ProgressView() }
                    }
                    .font(Typo.callout.weight(.medium))
                    .foregroundStyle(Brand.danger)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(removing != nil)
            }
        }
        .padding(Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }

    /// The keys that can approve logins and payments. Tap one to remove it.
    private var approvalKeys: some View {
        GroupedSection("Approval Keys", footer: "Each key lives in one device's Secure Enclave and signs your approvals. Tap a key to remove it.") {
            ForEach(keys) { key in
                if key.id != keys.first?.id { RowDivider() }
                Button {
                    pendingKeyRemoval = key
                } label: {
                    SettingsRow(systemImage: "key", title: key.thisSession ? "\(key.name) (this device)" : key.name,
                                subtitle: subtitle(for: key))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func subtitle(for key: ApprovalKey) -> String {
        if key.paymentsAllowedFrom > .now {
            return "Payments from \(key.paymentsAllowedFrom.formatted(date: .abbreviated, time: .shortened))"
        }
        guard let used = key.lastUsedAt else { return "Added \(key.createdAt.formatted(date: .abbreviated, time: .omitted)), not used yet" }
        return "Last used \(used.formatted(.relative(presentation: .named)))"
    }

    private func signOutOthers() async {
        isSigningOutOthers = true
        defer { isSigningOutOthers = false }
        do {
            try await AccountSecurityAPI(session: session).revokeOtherSessions()
            await load()
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? EmailAuthError.server.errorDescription
        }
    }

    private func remove(_ key: ApprovalKey) async {
        do {
            try await AccountSecurityAPI(session: session).revoke(key)
            keys.removeAll { $0.id == key.id }
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? EmailAuthError.server.errorDescription
        }
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            devices = try await AccountSecurityAPI(session: session).devices()
            errorMessage = nil
            keys = try await AccountSecurityAPI(session: session).approvalKeys()
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? EmailAuthError.server.errorDescription
        }
    }

    private func remove(_ device: DeviceSession) async {
        removing = device.id
        defer { removing = nil }
        do {
            try await AccountSecurityAPI(session: session).revoke(device)
            devices.removeAll { $0.id == device.id }
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? EmailAuthError.server.errorDescription
        }
    }
}

/// "Pair New Device": there is no pairing code or QR handshake yet. A new device joins by
/// signing in with the same e-mail address, so this sheet explains exactly that.
private struct PairDeviceSheet: View {
    let email: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: Spacing.l) {
                IconTile(systemImage: "iphone.and.arrow.forward", size: 56)
                Text("Add another device")
                    .font(Typo.title2)
                    .foregroundStyle(Brand.textPrimary)
                VStack(alignment: .leading, spacing: Spacing.s) {
                    step(1, "Install AUTHENTIC on the other device.")
                    step(2, "Sign in with \(email ?? "your e-mail address") and enter the code we send you.")
                    step(3, "The device appears in this list. Revoke it here at any time.")
                }
                Text("Your two-factor codes stay on the device where you added them; they are not copied to the new device.")
                    .font(Typo.footnote)
                    .foregroundStyle(Brand.textSecondary)
                Spacer()
                PillButton(title: "Done") { dismiss() }
            }
            .padding(Spacing.screen)
            .background(Brand.background.ignoresSafeArea())
            .navigationHeader("Pair New Device")
        }
        .presentationDetents([.medium, .large])
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
            Text("\(number)")
                .font(Typo.footnote.weight(.semibold))
                .frame(width: 24, height: 24)
                .background(Brand.surfaceMuted, in: Circle())
            Text(text)
                .font(Typo.callout)
                .foregroundStyle(Brand.textPrimary)
        }
    }
}
