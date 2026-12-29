import SwiftUI

/// Ten single-use codes for someone who loses every passkey. The server keeps only hashes, so a
/// new set is shown here once and can't be opened again.
struct RecoveryCodesView: View {
    @Environment(AuthSession.self) private var session

    @State private var status: RecoveryCodesStatus?
    @State private var newCodes: [String] = []
    @State private var isWorking = false
    @State private var errorMessage: String?
    @State private var needsNewSignIn = false
    @State private var confirmingReplace = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                if let errorMessage {
                    EmptyCardRow(systemImage: "exclamationmark.circle", text: errorMessage)
                    if needsNewSignIn {
                        PillButton(title: "Sign Out and Sign In Again", style: .outline) { session.signOut() }
                    }
                }
                if !newCodes.isEmpty {
                    codeList
                } else if let status {
                    overview(status)
                } else if errorMessage == nil {
                    ProgressView().frame(maxWidth: .infinity).padding(Spacing.xl)
                }
            }
            .padding(.horizontal, Spacing.m)
            .padding(.top, Spacing.m)
            .padding(.bottom, Spacing.xxl)
        }
        .background(Brand.groupedBackground.ignoresSafeArea())
        .navigationHeader("Recovery Codes")
        .task { if newCodes.isEmpty { await load() } }
        .confirmationDialog("Replace your recovery codes?", isPresented: $confirmingReplace, titleVisibility: .visible) {
            Button("Replace Codes", role: .destructive) { Task { await create() } }
        } message: {
            Text("The codes you saved before stop working.")
        }
    }

    @ViewBuilder private func overview(_ status: RecoveryCodesStatus) -> some View {
        GroupedSection(footer: "Lost every passkey? A code lets you sign in once, after your email code. Payments then wait 24 hours.") {
            SettingsRow(systemImage: "lifepreserver", title: "Codes left", value: "\(status.remaining)")
        }
        PillButton(title: status.createdAt == nil ? "Create Recovery Codes" : "Create New Codes", isLoading: isWorking) {
            if status.remaining > 0 { confirmingReplace = true } else { Task { await create() } }
        }
    }

    @ViewBuilder private var codeList: some View {
        Text("Save these codes now, somewhere other than this iPhone. They are shown only once, and each one works once.")
            .font(Typo.callout)
            .foregroundStyle(Brand.textPrimary)
        GroupedSection {
            VStack(spacing: Spacing.s) {
                ForEach(newCodes, id: \.self) { code in
                    Text(code)
                        .font(Typo.headline.monospaced())
                        .foregroundStyle(Brand.textPrimary)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, Spacing.m)
        }
        ShareLink(item: "AUTHENTIC recovery codes\n\n" + newCodes.joined(separator: "\n")) {
            Label("Save or Print", systemImage: "square.and.arrow.up")
                .font(Typo.headline)
                .foregroundStyle(Brand.primary)
                .frame(maxWidth: .infinity)
                .frame(height: Size.buttonHeight)
        }
        PillButton(title: "I've Saved Them") {
            newCodes = []
            Task { await load() }
        }
    }

    private func load() async {
        await perform { status = try await $0.recoveryCodes() }
    }

    private func create() async {
        isWorking = true
        defer { isWorking = false }
        await perform { newCodes = try await $0.createRecoveryCodes() }
    }

    private func perform(_ action: @MainActor (AccountSecurityAPI) async throws -> Void) async {
        errorMessage = nil
        needsNewSignIn = false
        do {
            try await action(AccountSecurityAPI(session: session))
        } catch {
            needsNewSignIn = (error as? UserDataError) == .signInAgain
            errorMessage = (error as? LocalizedError)?.errorDescription ?? EmailAuthError.server.errorDescription
        }
    }
}
