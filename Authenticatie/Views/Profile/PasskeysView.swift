import SwiftUI

/// The account's passkeys: see, add and remove them. The server refuses to remove the last one,
/// because that would quietly drop the second sign-in step.
struct PasskeysView: View {
    @Environment(AuthSession.self) private var session

    @State private var authenticator = PasskeyAuthenticator()
    @State private var passkeys: [PasskeyInfo] = []
    @State private var isLoaded = false
    @State private var isAdding = false
    @State private var errorMessage: String?
    @State private var pendingRemoval: PasskeyInfo?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                if let errorMessage {
                    EmptyCardRow(systemImage: "exclamationmark.circle", text: errorMessage)
                }
                if !passkeys.isEmpty {
                    GroupedSection("Your Passkeys", footer: passkeys.count == 1
                                   ? "This is your only passkey. Add another one before you can remove it."
                                   : "Tap a passkey to remove it.") {
                        ForEach(passkeys) { passkey in
                            if passkey.id != passkeys.first?.id { RowDivider() }
                            Button {
                                pendingRemoval = passkey
                            } label: {
                                SettingsRow(systemImage: "person.badge.key", title: passkey.name, subtitle: subtitle(for: passkey))
                            }
                            .buttonStyle(.plain)
                            .disabled(passkeys.count == 1)
                        }
                    }
                } else if isLoaded {
                    EmptyCardRow(systemImage: "person.badge.key",
                                 text: "No passkeys yet. With a passkey, signing in needs your email code and Face ID.")
                } else if errorMessage == nil {
                    ProgressView().frame(maxWidth: .infinity).padding(Spacing.xl)
                }
                if isLoaded {
                    PillButton(title: "Add a Passkey", systemImage: "plus", isLoading: isAdding) { Task { await add() } }
                }
            }
            .padding(.horizontal, Spacing.m)
            .padding(.top, Spacing.m)
            .padding(.bottom, Spacing.xxl)
        }
        .background(Brand.groupedBackground.ignoresSafeArea())
        .navigationHeader("Passkeys")
        .task { await load() }
        .refreshable { await load() }
        .confirmationDialog(pendingRemoval.map { "Remove the passkey \"\($0.name)\"?" } ?? "",
                            isPresented: Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }),
                            titleVisibility: .visible,
                            presenting: pendingRemoval) { passkey in
            Button("Remove Passkey", role: .destructive) { Task { await remove(passkey) } }
        } message: { _ in
            Text("You can't sign in with it any more. Also delete it in the iPhone's Passwords app.")
        }
    }

    private func subtitle(for passkey: PasskeyInfo) -> String {
        let used = passkey.lastUsedAt.map { "Last used \($0.formatted(.relative(presentation: .named)))" }
            ?? "Added \(passkey.createdAt.formatted(date: .abbreviated, time: .omitted))"
        return passkey.isSynced ? "\(used) · Synced" : used
    }

    private func load() async {
        do {
            passkeys = try await AccountSecurityAPI(session: session).passkeys()
            isLoaded = true
            errorMessage = nil
        } catch {
            show(error)
        }
    }

    private func add() async {
        guard !isAdding else { return }
        isAdding = true
        defer { isAdding = false }
        errorMessage = nil
        do {
            let service = session.service
            let challenge = try await service.passkeyRegistrationOptions(accessToken: session.validAccessToken())
            let passkey = try await authenticator.register(challenge)
            try await service.registerPasskey(passkey, ceremonyId: challenge.ceremonyId,
                                              accessToken: session.validAccessToken())
            await load()
        } catch let error as PasskeyError where error == .cancelled {
            // The user closed the system sheet.
        } catch {
            show(error)
        }
    }

    private func remove(_ passkey: PasskeyInfo) async {
        do {
            try await AccountSecurityAPI(session: session).remove(passkey)
            passkeys.removeAll { $0.id == passkey.id }
        } catch {
            show(error)
        }
    }

    private func show(_ error: any Error) {
        errorMessage = (error as? LocalizedError)?.errorDescription ?? EmailAuthError.server.errorDescription
    }
}
