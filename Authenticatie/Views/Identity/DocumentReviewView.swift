import SwiftUI

/// Step 3: show what was read, flag problems, and let the user confirm before a case is opened.
/// Nothing here verifies anyone: submitting starts a review on the server, which begins as "pending".
struct DocumentReviewView: View {
    let kind: DocumentKind
    let mrz: MRZResult
    var onRescan: () -> Void
    var onStarted: (IdentityVerification) -> Void

    @Environment(AuthSession.self) private var session
    @State private var confirmed = false
    @State private var isSubmitting = false
    @State private var errorMessage: String?

    private struct Issue: Identifiable {
        let id = UUID()
        let text: String
    }

    /// Problems that block submitting.
    private var issues: [Issue] {
        var list: [Issue] = []
        let failed = mrz.checks.filter { !$0.isValid }.map(\.field)
        if !failed.isEmpty {
            list.append(Issue(text: "Some characters weren't read correctly (\(failed.joined(separator: ", "))). Scan again."))
        }
        if !kind.matches(documentCode: mrz.documentCode) {
            list.append(Issue(text: "This doesn't look like a \(kind.title.lowercased()). Go back and choose the right document."))
        }
        if let expiry = mrz.expiry, expiry < Calendar.current.startOfDay(for: .now) {
            list.append(Issue(text: "This document expired on \(expiry.formatted(date: .long, time: .omitted)). Use a valid document."))
        } else if mrz.expiry == nil {
            list.append(Issue(text: "The expiry date couldn't be read. Scan again."))
        }
        return list
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text("Check your details")
                        .font(Typo.title)
                        .foregroundStyle(Brand.textPrimary)
                    Text("Compare these with your document. If anything is wrong, scan again.")
                        .font(Typo.callout)
                        .foregroundStyle(Brand.textSecondary)
                }

                ForEach(issues) { issue in
                    Label(issue.text, systemImage: "exclamationmark.triangle.fill")
                        .font(Typo.footnote)
                        .foregroundStyle(Brand.warning)
                        .padding(Spacing.s)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Brand.warningSoft, in: RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
                }

                VStack(spacing: 0) {
                    field("Surname", mrz.surname)
                    field("Given names", mrz.givenNames.isEmpty ? "–" : mrz.givenNames)
                    field("Document number", mrz.documentNumber)
                    field("Nationality", mrz.nationality)
                    field("Date of birth", mrz.birth().map(Self.format) ?? mrz.birthDate)
                    field("Sex", sexLabel)
                    field("Expiry date", mrz.expiry.map(Self.format) ?? mrz.expiryDate)
                    field("Issued by", mrz.issuingState, last: true)
                }
                .padding(.horizontal, Spacing.m)
                .cardStyle()

                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Label("What happens next", systemImage: "info.circle")
                        .font(Typo.footnote.weight(.semibold))
                        .foregroundStyle(Brand.textPrimary)
                    Text("Submitting starts a review of your identity. It does not verify you yet: the document still has to be checked as genuine, and a selfie and liveness check will follow. For now only the document type is sent to AUTHENTIC; the details above stay on this device and are discarded when you close this screen.")
                        .font(Typo.footnote)
                        .foregroundStyle(Brand.textSecondary)
                }
                .padding(Spacing.m)
                .background(Brand.surfaceMuted, in: RoundedRectangle(cornerRadius: Radius.field, style: .continuous))

                CheckboxRow(isOn: $confirmed, label: "These details match my document, and it's mine.")
                    .disabled(!issues.isEmpty)

                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.circle")
                        .font(Typo.footnote)
                        .foregroundStyle(Brand.danger)
                }

                VStack(spacing: Spacing.s) {
                    PillButton(title: "Submit for review", isEnabled: confirmed && issues.isEmpty, isLoading: isSubmitting) {
                        Task { await submit() }
                    }
                    PillButton(title: "Scan again", style: .secondary, action: onRescan)
                }
            }
            .padding(.horizontal, Spacing.m)
            .padding(.bottom, Spacing.xxl)
        }
        .background(Brand.background.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
    }

    private var sexLabel: String {
        switch mrz.sex {
        case "M": "Male"
        case "F": "Female"
        default: "Not specified"
        }
    }

    private func field(_ label: String, _ value: String, last: Bool = false) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(label)
                    .font(Typo.footnote)
                    .foregroundStyle(Brand.textSecondary)
                Spacer(minLength: Spacing.m)
                Text(value)
                    .font(Typo.callout.weight(.medium))
                    .foregroundStyle(Brand.textPrimary)
                    .multilineTextAlignment(.trailing)
            }
            .padding(.vertical, Spacing.s)
            if !last { Divider().overlay(Brand.separator) }
        }
        .accessibilityElement(children: .combine)
    }

    private static func format(_ date: Date) -> String {
        var style = Date.FormatStyle(date: .long, time: .omitted)
        style.timeZone = TimeZone(identifier: "UTC")!
        return date.formatted(style)
    }

    private func submit() async {
        isSubmitting = true
        defer { isSubmitting = false }
        let api = AccountSecurityAPI(session: session)
        do {
            let started = try await api.startVerification(kind)
            onStarted(started)
        } catch AccountSecurityError.verificationInProgress {
            // Another device started one: show that case instead.
            let current = try? await api.currentVerification()
            if let current {
                onStarted(current)
            } else {
                errorMessage = AccountSecurityError.verificationInProgress.errorDescription
            }
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? EmailAuthError.server.errorDescription
        }
    }
}
