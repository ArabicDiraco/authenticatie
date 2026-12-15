import SwiftUI

/// Entry point for identity verification (from Profile and Home).
/// Shows the steps when nothing was started, otherwise the case status exactly as the server reports it.
struct IdentityVerificationView: View {
    @Environment(AuthSession.self) private var session

    @State private var verification: IdentityVerification?
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var showingFlow = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                if isLoading && verification == nil {
                    ProgressView().frame(maxWidth: .infinity).padding(Spacing.xxl)
                } else if let verification {
                    VerificationStatusCard(verification: verification)
                    if verification.isRejected {
                        PillButton(title: "Start again") { showingFlow = true }
                    }
                } else {
                    intro
                }

                if let errorMessage {
                    EmptyCardRow(systemImage: "exclamationmark.circle", text: errorMessage)
                }
            }
            .padding(.horizontal, Spacing.m)
            .padding(.bottom, Spacing.xxl)
        }
        .background(Brand.groupedBackground.ignoresSafeArea())
        .navigationHeader("Identity Verification", subtitle: "Passport, ID card or residence permit")
        .refreshable { await load() }
        .task { await load() }
        .fullScreenCover(isPresented: $showingFlow) {
            VerificationFlowView { finished in
                if let finished { verification = finished }
                showingFlow = false
            }
        }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: Spacing.l) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("Verify your identity")
                    .font(Typo.title)
                    .foregroundStyle(Brand.textPrimary)
                Text("Arabic Diraco needs to know it's really you before some services can be used. It takes a few minutes.")
                    .font(Typo.callout)
                    .foregroundStyle(Brand.textSecondary)
            }

            VStack(spacing: 0) {
                step(1, "Choose your document", "Passport, ID card or residence permit")
                Divider().overlay(Brand.separator)
                step(2, "Scan the document", "The machine-readable lines are read on this device")
                Divider().overlay(Brand.separator)
                step(3, "Check your details", "You confirm what was read")
                Divider().overlay(Brand.separator)
                step(4, "Selfie & face match", "Not available yet", available: false)
                Divider().overlay(Brand.separator)
                step(5, "Review by AUTHENTIC", "You'll see the result here")
            }
            .padding(.horizontal, Spacing.m)
            .cardStyle()

            Label("Camera images are processed on your device and are not stored or uploaded.",
                  systemImage: "lock.shield")
                .font(Typo.footnote)
                .foregroundStyle(Brand.textSecondary)

            PillButton(title: "Start Verification") { showingFlow = true }
        }
    }

    private func step(_ number: Int, _ title: String, _ detail: String, available: Bool = true) -> some View {
        HStack(spacing: Spacing.s) {
            Text("\(number)")
                .font(Typo.footnote.weight(.semibold))
                .foregroundStyle(available ? Brand.textPrimary : Brand.textSecondary)
                .frame(width: 28, height: 28)
                .background(Brand.surfaceMuted, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(Typo.callout.weight(.semibold))
                    .foregroundStyle(available ? Brand.textPrimary : Brand.textSecondary)
                Text(detail)
                    .font(Typo.footnote)
                    .foregroundStyle(Brand.textSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, Spacing.s)
        .accessibilityElement(children: .combine)
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            verification = try await AccountSecurityAPI(session: session).currentVerification()
            errorMessage = nil
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? EmailAuthError.server.errorDescription
        }
    }
}

/// The case as the server reports it. "Verified" appears only when `IdentityVerification.isVerified`.
struct VerificationStatusCard: View {
    let verification: IdentityVerification

    private var headline: (title: String, detail: String, pill: String, kind: StatusPill.Kind) {
        if verification.isVerified {
            return ("Identity verified", "All checks passed.", "Verified", .secure)
        }
        switch verification.status {
        case "manual_review":
            return ("In review", "Someone at AUTHENTIC is checking your document.", "In review", .neutral)
        case "rejected":
            return ("Not verified", "We couldn't verify your identity with this document. You can start again.", "Rejected", .warning)
        default:
            return ("Submitted", "Your verification is waiting for document processing. Your identity is not verified yet.", "Pending", .neutral)
        }
    }

    var body: some View {
        let h = headline
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(h.title)
                        .font(Typo.title2)
                        .foregroundStyle(Brand.textPrimary)
                    Text(verification.document?.title ?? verification.documentType)
                        .font(Typo.footnote)
                        .foregroundStyle(Brand.textSecondary)
                }
                Spacer()
                StatusPill(text: h.pill, kind: h.kind)
            }
            Text(h.detail)
                .font(Typo.callout)
                .foregroundStyle(Brand.textSecondary)

            VStack(spacing: 0) {
                ForEach(verification.checks, id: \.name) { check in
                    HStack(spacing: Spacing.s) {
                        Image(systemName: check.isPassed ? "checkmark.circle.fill" : check.isFailed ? "xmark.circle.fill" : "circle.dotted")
                            .foregroundStyle(check.isPassed ? Brand.success : check.isFailed ? Brand.danger : Brand.textSecondary)
                        Text(check.title)
                            .font(Typo.callout)
                            .foregroundStyle(Brand.textPrimary)
                        Spacer()
                        Text(check.isPassed ? "Passed" : check.isFailed ? "Failed" : "Pending")
                            .font(Typo.footnote)
                            .foregroundStyle(Brand.textSecondary)
                    }
                    .padding(.vertical, Spacing.s)
                    .accessibilityElement(children: .combine)
                    if check.name != verification.checks.last?.name { Divider().overlay(Brand.separator) }
                }
            }

            Text("Started \(verification.createdAt.formatted(date: .abbreviated, time: .shortened))")
                .font(Typo.caption)
                .foregroundStyle(Brand.textSecondary)
        }
        .padding(Spacing.m)
        .cardStyle()
    }
}
