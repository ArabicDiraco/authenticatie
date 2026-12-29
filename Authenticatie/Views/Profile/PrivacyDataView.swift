import SwiftUI
import UniformTypeIdentifiers

/// "Your Data": download everything the server holds, or delete the account.
/// Deletion starts after a waiting period and can be cancelled here until then.
struct PrivacyDataView: View {
    private enum Work { case export, delete, cancel }

    @Environment(AuthSession.self) private var session

    @State private var deletion: AccountDeletionRequest?
    /// False until the server told us whether a deletion is scheduled.
    @State private var isLoaded = false
    @State private var working: Work?
    @State private var errorMessage: String?
    @State private var needsNewSignIn = false
    @State private var confirmingDeletion = false
    @State private var export: ExportedData?
    @State private var showingExporter = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                if let errorMessage {
                    EmptyCardRow(systemImage: "exclamationmark.circle", text: errorMessage)
                    if needsNewSignIn {
                        PillButton(title: "Sign Out and Sign In Again", style: .outline) { session.signOut() }
                    }
                }

                GroupedSection("Your Data",
                               footer: "One file with your account, details, devices, approvals and security log. Your two-factor codes are not in it: they only exist on this iPhone.") {
                    Button {
                        Task { await downloadData() }
                    } label: {
                        SettingsRow(systemImage: "square.and.arrow.down", title: "Download My Data") {
                            if working == .export { ProgressView() }
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(working != nil)
                }

                deletionSection
            }
            .padding(.horizontal, Spacing.m)
            .padding(.top, Spacing.m)
            .padding(.bottom, Spacing.xxl)
        }
        .background(Brand.groupedBackground.ignoresSafeArea())
        .navigationHeader("Your Data")
        .task { await load() }
        .refreshable { await load() }
        .fileExporter(isPresented: $showingExporter, document: export, contentType: .json,
                      defaultFilename: "authentic-export") { result in
            export = nil
            if case .failure = result { errorMessage = "The file couldn't be saved. Please try again." }
        }
        .confirmationDialog("Delete your AUTHENTIC account?", isPresented: $confirmingDeletion, titleVisibility: .visible) {
            Button("Delete Account", role: .destructive) { Task { await requestDeletion() } }
        } message: {
            Text("Your name, email addresses and passkeys are erased and every device is signed out, after a waiting period. You can cancel until then.")
        }
    }

    @ViewBuilder private var deletionSection: some View {
        if let deletion {
            GroupedSection("Delete Account",
                           footer: "Until that date your account works as usual. Afterwards it can't be restored.") {
                SettingsRow(systemImage: "calendar.badge.exclamationmark", title: "Deletion scheduled",
                            subtitle: "On \(deletion.scheduledFor.formatted(date: .long, time: .omitted))",
                            subtitleColor: Brand.danger)
            }
            PillButton(title: "Keep My Account", isEnabled: working == nil, isLoading: working == .cancel) {
                Task { await cancelDeletion() }
            }
        } else if isLoaded {
            GroupedSection("Delete Account",
                           footer: "The security log and past approvals are kept without your name or email address, because the law can require it.") {
                Button {
                    confirmingDeletion = true
                } label: {
                    HStack {
                        Text("Delete Account")
                            .font(Typo.callout)
                            .foregroundStyle(Brand.danger)
                        Spacer()
                        if working == .delete { ProgressView() }
                    }
                    .frame(minHeight: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(working != nil)
            }
        }
    }

    private func load() async {
        await perform(nil) {
            deletion = try await $0.pendingDeletion()
            isLoaded = true
        }
    }

    private func downloadData() async {
        await perform(.export) {
            export = ExportedData(data: try await $0.exportData())
            showingExporter = true
        }
    }

    private func requestDeletion() async {
        await perform(.delete) { deletion = try await $0.requestDeletion() }
    }

    private func cancelDeletion() async {
        await perform(.cancel) {
            try await $0.cancelDeletion()
            deletion = nil
        }
    }

    private func perform(_ work: Work?, _ action: @MainActor (AccountSecurityAPI) async throws -> Void) async {
        working = work
        defer { working = nil }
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

/// The export, handed straight to the system's save sheet; the app keeps no copy.
private struct ExportedData: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    let data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
