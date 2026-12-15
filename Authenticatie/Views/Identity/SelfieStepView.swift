import SwiftUI

/// Step 4: Selfie & Face Match, same layout as the design. Liveness and face matching need a
/// certified provider and explicit consent, and neither exists yet, so the camera is not opened
/// and no face is processed. The user can submit the document; the case stays unverified until
/// those checks genuinely pass on the server.
struct SelfieStepView: View {
    let kind: DocumentKind
    var onSubmitted: (IdentityVerification) -> Void

    @Environment(AuthSession.self) private var session
    @State private var isSubmitting = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Brand.surfaceMuted
                Ellipse()
                    .strokeBorder(Brand.textSecondary.opacity(0.5), style: StrokeStyle(lineWidth: 2, dash: [7, 6]))
                    .frame(width: 190, height: 250)
                Image(systemName: "person.fill")
                    .font(.system(size: 96, weight: .ultraLight))
                    .foregroundStyle(Brand.textSecondary.opacity(0.35))
            }
            .frame(height: 320)
            .overlay(alignment: .bottom) {
                Text("The selfie check isn't available yet")
                    .font(Typo.footnote.weight(.medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, Spacing.m)
                    .padding(.vertical, Spacing.xs)
                    .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
                    .padding(.bottom, Spacing.m)
            }
            .accessibilityHidden(true)

            VStack(spacing: Spacing.xs) {
                Text("Not available yet")
                    .font(Typo.title2)
                    .foregroundStyle(Brand.textPrimary)
                Text("Liveness and face match need a certified provider, which AUTHENTIC hasn't connected yet. You can submit your document now; your identity stays unverified until these checks are done.")
                    .font(Typo.footnote)
                    .foregroundStyle(Brand.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, Spacing.xl)
            .padding(.top, Spacing.l)

            if let errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.circle")
                    .font(Typo.footnote)
                    .foregroundStyle(Brand.danger)
                    .padding(.horizontal, Spacing.m)
                    .padding(.top, Spacing.s)
            }

            Spacer()

            Text("Only the document type is sent. The details you scanned stay on this device.")
                .font(Typo.caption.weight(.regular))
                .foregroundStyle(Brand.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Spacing.xl)
                .padding(.bottom, Spacing.s)
            PillButton(title: "Submit Document for Review", isLoading: isSubmitting) {
                Task { await submit() }
            }
            .padding(.horizontal, Spacing.m)
            .padding(.bottom, Spacing.m)
        }
        .background(Brand.background.ignoresSafeArea())
        .navigationHeader("Take a Selfie", subtitle: "Confirm that you are the document owner")
    }

    private func submit() async {
        isSubmitting = true
        defer { isSubmitting = false }
        errorMessage = nil
        let api = AccountSecurityAPI(session: session)
        do {
            onSubmitted(try await api.startVerification(kind))
        } catch AccountSecurityError.verificationInProgress {
            // Another device started one: show that case instead.
            let current = try? await api.currentVerification()
            if let current {
                onSubmitted(current)
            } else {
                errorMessage = AccountSecurityError.verificationInProgress.errorDescription
            }
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? EmailAuthError.server.errorDescription
        }
    }
}

/// Step 5: Processing Verification. Shows the case exactly as the server reports it. The ring is
/// the share of steps that are really done; "verified" appears only via `IdentityVerification.isVerified`.
struct VerificationSubmittedView: View {
    let verification: IdentityVerification
    var onReturn: () -> Void

    private struct Row: Identifiable {
        let id: String
        let text: String
        let state: CheckCaption.Status
    }

    private var rows: [Row] {
        var list = [
            Row(id: "scan", text: "Document scanned on this device", state: .done),
            Row(id: "submitted", text: "Submitted for review", state: .done),
        ]
        for check in verification.checks {
            let state: CheckCaption.Status = check.isPassed ? .done : check.isFailed ? .failed
                : check.name == "liveness" || check.name == "face_match" ? .unavailable : .pending
            let suffix = state == .unavailable ? " · not available yet" : state == .pending ? " · waiting" : ""
            list.append(Row(id: check.name, text: check.title + suffix, state: state))
        }
        return list
    }

    private var fraction: Double {
        rows.isEmpty ? 0 : Double(rows.filter { $0.state == .done }.count) / Double(rows.count)
    }

    private var title: String {
        if verification.isVerified { return "Identity Verified" }
        if verification.isRejected { return "Not Verified" }
        return verification.status == "manual_review" ? "In Review" : "Waiting for Review"
    }

    var body: some View {
        VStack(spacing: Spacing.l) {
            ZStack {
                Circle().stroke(Brand.separator, lineWidth: 6)
                Circle()
                    .trim(from: 0, to: fraction)
                    .stroke(Brand.success, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.system(size: 40, weight: .light))
                    .foregroundStyle(Brand.primary)
            }
            .frame(width: 120, height: 120)
            .padding(.top, Spacing.xl)
            .accessibilityHidden(true)

            Text(title)
                .font(Typo.title2)
                .foregroundStyle(Brand.textPrimary)

            VStack(alignment: .leading, spacing: Spacing.s) {
                ForEach(rows) { row in
                    CheckCaption(text: row.text, state: row.state)
                        .font(Typo.callout)
                }
            }
            .padding(Spacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardStyle()
            .padding(.horizontal, Spacing.m)

            Spacer()

            Text(verification.isVerified
                 ? "All checks passed."
                 : "Your identity is not verified yet. You'll see the result in Profile.")
                .font(Typo.footnote)
                .foregroundStyle(Brand.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Spacing.xl)
            PillButton(title: "Return to Dashboard", action: onReturn)
                .padding(.horizontal, Spacing.m)
                .padding(.bottom, Spacing.m)
        }
        .background(Brand.background.ignoresSafeArea())
        .navigationHeader("Processing Verification")
        .navigationBarBackButtonHidden()
    }
}
