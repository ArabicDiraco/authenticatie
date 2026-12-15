import SwiftUI

/// Approvals tab. Sign-in and payment approvals need the approval service (push + a device-bound
/// key in the Secure Enclave, every approval signed over the exact request), which does not exist
/// yet. Until it does, this tab says so instead of showing anything that looks approvable.
struct ApprovalsView: View {
    var body: some View {
        NavigationStack {
            VStack(spacing: Spacing.m) {
                Spacer()
                IconTile(systemImage: "checkmark.shield", size: 64)
                Text("No requests")
                    .font(Typo.title2)
                    .foregroundStyle(Brand.textPrimary)
                Text("When you sign in to Arabic Diraco or approve a payment, the request will appear here. You'll see exactly what you approve — for payments the amount, currency and recipient — and confirm with Face ID.")
                    .font(Typo.callout)
                    .foregroundStyle(Brand.textSecondary)
                    .multilineTextAlignment(.center)
                StatusPill(text: "Not available yet", kind: .neutral)
                    .padding(.top, Spacing.xs)
                Spacer()
                Spacer()
            }
            .padding(.horizontal, Spacing.screen)
            .frame(maxWidth: .infinity)
            .background(Brand.background.ignoresSafeArea())
            .navigationTitle("Approvals")
        }
    }
}

#Preview {
    ApprovalsView()
}
