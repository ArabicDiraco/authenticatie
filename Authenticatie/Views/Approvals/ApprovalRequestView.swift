import SwiftUI
import UIKit

/// "Security Approval", as in the design: one login or payment request from a service such as
/// Arabic Diraco. Opened by scanning the service's QR code in AUTHENTIC, or by the service's app
/// on this iPhone (authentic://login/…).
///
/// Approving signs the exact request (service, code, challenge and, for payments, amount,
/// currency and recipient) with this iPhone's Secure Enclave key, which needs Face ID.
/// The server checks that signature; a generic "yes" can't approve anything else.
struct LoginApprovalFlow: View {
    let link: LoginLink
    var onDone: () -> Void

    @Environment(AuthSession.self) private var session
    @Environment(\.openURL) private var openURL

    private enum Phase {
        case loading
        case ready(LoginRequestDetails)
        case working(LoginRequestDetails)
        case finished(LoginRequestDetails, approved: Bool)
        case failed(String)
    }

    @State private var phase: Phase = .loading
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Group {
                switch phase {
                case .loading:
                    ProgressView("Opening request…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                case .ready(let details), .working(let details):
                    ApprovalRequestView(details: details, isWorking: isWorking, error: error,
                                        onApprove: { Task { await decide(details, .approve) } },
                                        onReject: { Task { await decide(details, .reject) } })
                case .finished(let details, let approved):
                    finished(details, approved: approved)
                case .failed(let message):
                    failed(message)
                }
            }
            .background(Brand.background.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        onDone()
                    } label: {
                        BrandIcon("Icon-Close", size: 16)
                    }
                    .accessibilityLabel("Close")
                }
            }
        }
        .task { await load() }
        .interactiveDismissDisabled(isWorking)
    }

    private var isWorking: Bool {
        if case .working = phase { return true }
        return false
    }

    private func load() async {
        do {
            let details = try await AccountSecurityAPI(session: session).claim(link)
            // Only an open request is shown. A used or expired one is an error, never "logged in".
            try ApprovalState.checkOpen(details)
            phase = .ready(details)
        } catch {
            phase = .failed((error as? LocalizedError)?.errorDescription ?? EmailAuthError.server.errorDescription ?? "")
        }
    }

    private func decide(_ details: LoginRequestDetails, _ decision: ApprovalDecision) async {
        error = nil
        phase = .working(details)
        let api = AccountSecurityAPI(session: session)
        do {
            let result: LoginRequestDetails
            if decision == .approve {
                if details.isPayment && DeviceIntegrity.isCompromised { throw LoginApprovalError.compromisedDevice }
                let reason = details.transaction.map { "Approve \($0.formattedAmount) to \($0.recipient)" }
                    ?? "Log in to \(details.clientName)"
                func approve() async throws -> LoginRequestDetails {
                    let key = try await DeviceKeyStore.registeredKey(api: api)
                    let signature = try await DeviceKeyStore.signAsync(ApprovalPayload.make(details, decision: .approve),
                                                                        handle: key.handle, reason: reason)
                    return try await api.decide(details, .approve, deviceKeyId: key.id, signature: signature)
                }
                do {
                    result = try await approve()
                } catch LoginApprovalError.needsRebind {
                    result = try await approve() // the key was bound to an older session: bind it and retry once
                }
            } else {
                result = try await api.decide(details, .reject, deviceKeyId: nil, signature: nil)
            }
            try ApprovalState.checkDecided(result, as: decision)
            UINotificationFeedbackGenerator().notificationOccurred(decision == .approve ? .success : .warning)
            phase = .finished(result, approved: decision == .approve)
        } catch LoginApprovalError.cancelled {
            phase = .ready(details)
            error = LoginApprovalError.cancelled.errorDescription
        } catch let failure as LoginApprovalError where [.expired, .alreadyAnswered, .notFound, .claimedElsewhere, .unexpectedAnswer].contains(failure) {
            // The request is over: no buttons any more, only what happened.
            phase = .failed(failure.errorDescription ?? "")
        } catch {
            phase = .ready(details)
            self.error = (error as? LocalizedError)?.errorDescription ?? EmailAuthError.server.errorDescription
        }
    }

    /// For a request started from a button in the service's own app: its registered return URL, plus
    /// the request id and outcome. Only a hint for that app. The service learns the real outcome
    /// from the AUTHENTIC server with its client secret, never from this URL.
    private func returnURL(_ details: LoginRequestDetails, approved: Bool) -> URL? {
        guard details.channel == "app", let raw = details.returnUrl,
              var components = URLComponents(string: raw) else { return nil }
        components.queryItems = (components.queryItems ?? []) + [
            URLQueryItem(name: "authentic_request", value: details.id),
            URLQueryItem(name: "authentic_status", value: approved ? "approved" : "rejected"),
        ]
        return components.url
    }

    private func finished(_ details: LoginRequestDetails, approved: Bool) -> some View {
        VStack(spacing: Spacing.l) {
            Spacer()
            if approved {
                VerifiedBadge(size: 110)
            } else {
                IconTile(asset: "Icon-Close", tone: .danger, size: 90)
            }
            Text(approved ? (details.isPayment ? "Payment approved" : "You're logged in") : "Request rejected")
                .font(Typo.title2)
                .foregroundStyle(Brand.textPrimary)
            Text(approved
                 ? (details.channel == "app" ? "Go back to \(details.clientName) to continue." : "Continue on the other screen at \(details.clientName).")
                 : "\(details.clientName) was told you didn't approve this. If you didn't start it, nothing else is needed.")
                .font(Typo.callout)
                .foregroundStyle(Brand.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Spacing.xl)
            Spacer()
            if let returnUrl = returnURL(details, approved: approved) {
                PillButton(title: "Back to \(details.clientName)") {
                    openURL(returnUrl)
                    onDone()
                }
            }
            PillButton(title: "Done", style: returnURL(details, approved: approved) != nil ? .outline : .primary, action: onDone)
        }
        .padding(Spacing.m)
        .navigationHeader("Security Approval")
    }

    private func failed(_ message: String) -> some View {
        VStack(spacing: Spacing.m) {
            Spacer()
            IconTile(asset: "Icon-Alert", tone: .warning, size: 72)
            Text("Can't open this request")
                .font(Typo.title2)
                .foregroundStyle(Brand.textPrimary)
            Text(message)
                .font(Typo.callout)
                .foregroundStyle(Brand.textSecondary)
                .multilineTextAlignment(.center)
            Spacer()
            PillButton(title: "Close", action: onDone)
        }
        .padding(Spacing.m)
        .navigationHeader("Security Approval")
    }
}

/// The request itself, laid out as the design's Push Approval screen.
struct ApprovalRequestView: View {
    let details: LoginRequestDetails
    var isWorking = false
    var error: String?
    var onApprove: () -> Void
    var onReject: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            content(remaining: max(0, Int(details.expiresAt.timeIntervalSince(timeline.date).rounded(.up))))
        }
        .navigationHeader("Security Approval")
    }

    private func content(remaining: Int) -> some View {
        let expired = remaining == 0
        return ScrollView {
            VStack(spacing: Spacing.l) {
                HStack(spacing: Spacing.s) {
                    ServiceIcon(name: details.clientName, domain: details.clientDomain, size: 32)
                    Text(details.isPayment ? "\(details.clientName) payment" : "\(details.clientName) sign-in attempt")
                        .font(Typo.callout.weight(.medium))
                        .foregroundStyle(Brand.textPrimary)
                    Spacer()
                }
                .padding(Spacing.s)
                .cardStyle(radius: Radius.field)

                Text(details.isPayment ? "Do you want to approve this payment?" : "Are you trying to log in?")
                    .font(Typo.title2)
                    .foregroundStyle(Brand.textPrimary)
                    .multilineTextAlignment(.center)

                // The service code, large, to compare with the one under the code on the other screen.
                VStack(spacing: Spacing.xxs) {
                    Text(details.displayCode)
                        .font(.system(size: 34, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Brand.textPrimary)
                        .accessibilityLabel("Code \(details.displayCode.map(String.init).joined(separator: " "))")
                    Text("Same code on the \(details.clientName) screen?")
                        .font(Typo.footnote)
                        .foregroundStyle(Brand.textSecondary)
                }

                if let transaction = details.transaction {
                    VStack(spacing: Spacing.xxs) {
                        Text(transaction.formattedAmount)
                            .font(.system(size: 34, weight: .bold).monospacedDigit())
                            .foregroundStyle(Brand.textPrimary)
                        Text("to \(transaction.recipient)")
                            .font(Typo.callout)
                            .foregroundStyle(Brand.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                }

                VStack(alignment: .leading, spacing: Spacing.xs) {
                    detail("Service", details.clientDomain.map { "\(details.clientName) (\($0))" } ?? details.clientName)
                    detail("Device", details.requesterDevice ?? "Not shared by \(details.clientName)")
                    detail("Location", details.requesterLocation ?? "Not shared by \(details.clientName)")
                    if let ip = details.requesterIp { detail("IP", ip) }
                    detail("Time", details.createdAt.formatted(.relative(presentation: .named)))
                }
                .padding(Spacing.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardStyle(radius: Radius.field)
                .concealedWhenCaptured(ownScreen: true)

                Text("Only approve if you started this yourself and the code matches the one on the other screen.")
                    .font(Typo.footnote)
                    .foregroundStyle(Brand.textSecondary)
                    .multilineTextAlignment(.center)

                if details.isPayment {
                    // Against "safe account" and fake bank employee scams (authorised push payment fraud).
                    Text("\(details.clientName) and AUTHENTIC will never call or message you to ask for an approval. If someone does, reject this and hang up.")
                        .font(Typo.footnote.weight(.medium))
                        .foregroundStyle(Brand.warning)
                        .multilineTextAlignment(.center)
                }

                if DeviceIntegrity.isCompromised {
                    notice(details.isPayment
                           ? "This iPhone appears to be modified (jailbroken). Payments can't be approved on it."
                           : "This iPhone appears to be modified (jailbroken). Approving here is less safe.",
                           icon: "Icon-Alert")
                        .foregroundStyle(Brand.danger)
                }

                if let error {
                    notice(error, icon: "Icon-Error")
                        .foregroundStyle(Brand.danger)
                }
            }
            .padding(.horizontal, Spacing.m)
            .padding(.top, Spacing.m)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: Spacing.s) {
                PillButton(title: "Yes, Approve with Face ID", isEnabled: !expired, isLoading: isWorking, action: onApprove)
                PillButton(title: "No, Reject", style: .outline, isEnabled: !isWorking, action: onReject)
                Text(expired ? "This request has expired" : String(format: "Expires in %02d:%02d", remaining / 60, remaining % 60))
                    .font(Typo.footnote.monospacedDigit())
                    .foregroundStyle(expired ? Brand.danger : Brand.textSecondary)
            }
            .padding(.horizontal, Spacing.m)
            .padding(.vertical, Spacing.s)
            .background(Brand.background)
        }
    }

    private func notice(_ text: String, icon: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
            BrandIcon(icon, size: 14)
                .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 2 }
            Text(text)
        }
        .font(Typo.footnote)
    }

    private func detail(_ label: String, _ value: String) -> some View {
        Text("\(Text(label + ":").fontWeight(.semibold)) \(value)")
            .font(Typo.callout)
            .foregroundStyle(Brand.textPrimary)
    }
}
