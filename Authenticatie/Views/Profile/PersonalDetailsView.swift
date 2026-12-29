import SwiftUI

/// Name and date of birth, stored encrypted on the server. Entered by the user, so never shown
/// as verified. Saving is only possible after loading: a save replaces the whole profile.
struct PersonalDetailsView: View {
    @Environment(AuthSession.self) private var session
    @Environment(\.dismiss) private var dismiss

    @State private var saved: UserProfileDetails?
    @State private var draft = UserProfileDetails()
    @State private var errorMessage: String?
    @State private var isSaving = false
    @FocusState private var firstNameFocused: Bool
    @FocusState private var middleNameFocused: Bool
    @FocusState private var lastNameFocused: Bool

    private static let earliest = UserProfileDetails.dayFormatter.date(from: "1900-01-01") ?? .distantPast
    private static let initial = UserProfileDetails.dayFormatter.date(from: "1990-01-01") ?? .now

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                if let errorMessage {
                    EmptyCardRow(systemImage: "exclamationmark.circle", text: errorMessage)
                }
                if saved != nil {
                    form
                } else if errorMessage == nil {
                    ProgressView().frame(maxWidth: .infinity).padding(Spacing.xl)
                } else {
                    PillButton(title: "Try Again", style: .outline) { Task { await load() } }
                }
            }
            .padding(.horizontal, Spacing.m)
            .padding(.top, Spacing.m)
            .padding(.bottom, Spacing.xxl)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Brand.groupedBackground.ignoresSafeArea())
        .navigationHeader("Personal Details")
        .task { if saved == nil { await load() } }
    }

    @ViewBuilder private var form: some View {
        BrandTextField(label: "First name", text: text(\.firstName), focus: $firstNameFocused)
            .textContentType(.givenName)
        BrandTextField(label: "Middle name (optional)", text: text(\.middleName), focus: $middleNameFocused)
            .textContentType(.middleName)
        BrandTextField(label: "Last name", text: text(\.lastName), focus: $lastNameFocused)
            .textContentType(.familyName)

        GroupedSection(footer: "Stored encrypted on the AUTHENTIC server. These details are what you enter yourself; they are not a verified identity.") {
            SettingsRow(systemImage: "calendar", title: "Date of birth") {
                if let birthday = draft.birthday {
                    DatePicker("Date of birth",
                               selection: Binding(get: { birthday }, set: { draft.birthday = $0 }),
                               in: Self.earliest...Date.now, displayedComponents: .date)
                        .labelsHidden()
                        .environment(\.timeZone, .gmt)
                } else {
                    Button("Add") { draft.birthday = Self.initial }
                        .font(Typo.callout.weight(.medium))
                        .foregroundStyle(Brand.interactive)
                }
            }
            if draft.dateOfBirth != nil {
                RowDivider()
                Button {
                    draft.dateOfBirth = nil
                } label: {
                    SettingsRow(systemImage: "xmark.circle", title: "Remove date of birth")
                }
                .buttonStyle(.plain)
            }
        }

        PillButton(title: "Save", isEnabled: draft != saved, isLoading: isSaving) { Task { await save() } }
    }

    private func text(_ field: WritableKeyPath<UserProfileDetails, String?>) -> Binding<String> {
        Binding(get: { draft[keyPath: field] ?? "" }, set: { draft[keyPath: field] = $0.isEmpty ? nil : $0 })
    }

    private func load() async {
        errorMessage = nil
        do {
            let profile = try await AccountSecurityAPI(session: session).profile()
            saved = profile
            draft = profile
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? EmailAuthError.server.errorDescription
        }
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        errorMessage = nil
        do {
            saved = try await AccountSecurityAPI(session: session).save(draft)
            dismiss()
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? EmailAuthError.server.errorDescription
        }
    }
}
