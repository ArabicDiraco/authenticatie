import SwiftUI

/// Devices tab: every device signed in to this account (server sessions). Removing one ends
/// its session immediately; removing this device signs this app out.
struct DevicesView: View {
    @Environment(AuthSession.self) private var session

    @State private var devices: [DeviceSession] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var pendingRemoval: DeviceSession?
    @State private var removing: DeviceSession.ID?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.m) {
                    Text("These devices are signed in to your AUTHENTIC account. If you don't recognise one, remove it.")
                        .font(Typo.callout)
                        .foregroundStyle(Brand.textSecondary)

                    if let errorMessage {
                        EmptyCardRow(systemImage: "exclamationmark.circle", text: errorMessage)
                    } else if isLoading && devices.isEmpty {
                        ProgressView().frame(maxWidth: .infinity).padding(Spacing.xl)
                    }

                    ForEach(devices) { device in
                        VStack(alignment: .leading, spacing: Spacing.s) {
                            DeviceRow(device: device)
                            VStack(alignment: .leading, spacing: Spacing.xxs) {
                                detail("Signed in", device.createdAt.formatted(date: .abbreviated, time: .shortened))
                                detail("Last active", device.lastSeenAt.formatted(.relative(presentation: .named)))
                                if let ip = device.ip { detail("IP address", ip) }
                            }
                            PillButton(title: device.current ? "Sign out this device" : "Remove device",
                                       style: .secondary,
                                       isLoading: removing == device.id) {
                                pendingRemoval = device
                            }
                        }
                        .padding(Spacing.m)
                        .cardStyle()
                    }
                }
                .padding(.horizontal, Spacing.m)
                .padding(.bottom, Spacing.xxl)
            }
            .background(Brand.background.ignoresSafeArea())
            .navigationTitle("Devices")
            .refreshable { await load() }
            .task { await load() }
            .confirmationDialog(pendingRemoval.map { "Remove \($0.displayName)?" } ?? "",
                                isPresented: Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }),
                                titleVisibility: .visible,
                                presenting: pendingRemoval) { device in
                Button(device.current ? "Sign out" : "Remove", role: .destructive) {
                    Task { await remove(device) }
                }
            } message: { device in
                Text(device.current
                     ? "You'll need to sign in again with your email. Your codes stay on this device."
                     : "That device is signed out immediately and needs your email to sign in again.")
            }
        }
    }

    private func detail(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).foregroundStyle(Brand.textSecondary)
            Spacer()
            Text(value).foregroundStyle(Brand.textPrimary)
        }
        .font(Typo.footnote)
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            devices = try await AccountSecurityAPI(session: session).devices()
            errorMessage = nil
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
