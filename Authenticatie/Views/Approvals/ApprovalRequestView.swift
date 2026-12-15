import SwiftUI

/// A sign-in or payment request waiting for the user's decision.
///
/// NOT CONNECTED YET. Nothing in the app creates an `ApprovalRequest` or shows this screen:
/// that needs the approval service (push delivery plus a device-bound key in the Secure Enclave).
/// When it exists, approving must sign the exact request (for payments: amount, currency and
/// recipient) with that key, whose use requires Face ID. A generic "yes" must never authorise an
/// unrelated transaction. This view only displays the request and reports the user's choice.
struct ApprovalRequest: Identifiable, Hashable {
    struct Payment: Hashable {
        let amount: Decimal
        let currency: String
        let recipient: String
    }

    let id: UUID
    /// "Arabic Diraco"
    let service: String
    /// "MacBook Pro"
    let device: String
    /// "Amsterdam, NL", when the server could tell.
    let location: String?
    let requestedAt: Date
    let expiresAt: Date
    /// Set for payment approvals; the screen then shows exactly what is being paid, to whom.
    let payment: Payment?
}

/// "Security Approval", as in the design.
struct ApprovalRequestView: View {
    let request: ApprovalRequest
    var isWorking = false
    var onApprove: () -> Void
    var onReject: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            content(remaining: max(0, Int(request.expiresAt.timeIntervalSince(timeline.date).rounded(.up))))
        }
        .background(Brand.background.ignoresSafeArea())
        .navigationHeader("Security Approval")
    }

    private func content(remaining: Int) -> some View {
        let expired = remaining == 0
        return VStack(spacing: Spacing.l) {
            HStack(spacing: Spacing.s) {
                ServiceIcon(name: request.service, size: 32)
                Text(request.payment == nil ? "\(request.service) sign-in attempt" : "\(request.service) payment")
                    .font(Typo.callout.weight(.medium))
                    .foregroundStyle(Brand.textPrimary)
                Spacer()
            }
            .padding(Spacing.s)
            .cardStyle(radius: Radius.field)

            Text(request.payment == nil ? "Are you trying to log in?" : "Do you want to approve this payment?")
                .font(Typo.title2)
                .foregroundStyle(Brand.textPrimary)
                .multilineTextAlignment(.center)

            VStack(alignment: .leading, spacing: Spacing.xs) {
                if let payment = request.payment {
                    detail("Amount", payment.amount.formatted(.currency(code: payment.currency)))
                    detail("To", payment.recipient)
                }
                detail("Device", request.device)
                if let location = request.location { detail("Location", location) }
                detail("Time", request.requestedAt.formatted(.relative(presentation: .named)))
            }
            .padding(Spacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardStyle(radius: Radius.field)

            Image(systemName: "laptopcomputer.and.iphone")
                .font(.system(size: 84, weight: .ultraLight))
                .foregroundStyle(Brand.textSecondary)
                .padding(.vertical, Spacing.m)
                .accessibilityHidden(true)

            Spacer(minLength: 0)

            VStack(spacing: Spacing.s) {
                PillButton(title: "Yes, Approve with Face ID", isEnabled: !expired, isLoading: isWorking, action: onApprove)
                PillButton(title: "No, Reject", style: .outline, isEnabled: !isWorking, action: onReject)
                Text(expired ? "This request has expired" : String(format: "Expires in %02d:%02d", remaining / 60, remaining % 60))
                    .font(Typo.footnote.monospacedDigit())
                    .foregroundStyle(expired ? Brand.danger : Brand.textSecondary)
                    .padding(.top, Spacing.xxs)
            }
        }
        .padding(.horizontal, Spacing.m)
        .padding(.top, Spacing.m)
        .padding(.bottom, Spacing.l)
    }

    private func detail(_ label: String, _ value: String) -> some View {
        Text("\(Text(label + ":").fontWeight(.semibold)) \(value)")
            .font(Typo.callout)
            .foregroundStyle(Brand.textPrimary)
    }
}

#Preview("Design preview only") {
    NavigationStack {
        ApprovalRequestView(
            request: ApprovalRequest(id: UUID(), service: "Arabic Diraco", device: "MacBook Pro",
                                     location: "Amsterdam, NL", requestedAt: .now, expiresAt: .now.addingTimeInterval(105),
                                     payment: nil),
            onApprove: {}, onReject: {})
    }
}
