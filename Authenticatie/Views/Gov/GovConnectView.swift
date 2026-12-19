import SwiftUI

/// Gov Connect, for accounts with government status only (`GET /v1/gov/me`).
///
/// Laid out as the design: a plain white page, a round avatar, "Hi {name}", one "Gov Connect"
/// button, and at the bottom the person's IRP-ID above a grey copyright band.
/// The server decides who has gov status. If it answers 403 (never granted, or revoked since the
/// Home card was shown) this screen says so and shows no button.
struct GovConnectView: View {
    @Environment(AuthSession.self) private var session
    /// What Home already loaded, so the page draws at once; it is checked again on appear.
    var initial: GovStatus?

    @State private var state: LoadState = .loading
    @State private var showingBrowser = false

    private enum LoadState: Equatable {
        case loading
        case active(GovStatus)
        case denied
        case failed(String)
    }

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            content
            Spacer()
            footer
        }
        .frame(maxWidth: .infinity)
        .background(Brand.background.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if let initial { state = .active(initial) }
            await load()
        }
        .fullScreenCover(isPresented: $showingBrowser) {
            SecureBrowserView()
        }
    }

    @ViewBuilder private var content: some View {
        switch state {
        case .loading:
            ProgressView()
        case .active(let gov):
            VStack(spacing: Spacing.xxl) {
                avatar(gov.firstName)
                Text(greeting(gov.firstName))
                    .font(.system(size: 40, weight: .bold))
                    .foregroundStyle(Brand.textPrimary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, Spacing.l)
                GovConnectButton { showingBrowser = true }
            }
        case .denied:
            message(systemImage: "lock",
                    title: "Gov Connect is not available",
                    text: "Gov Connect is only for accounts with government status.")
        case .failed(let text):
            message(systemImage: "wifi.exclamationmark", title: "Can't check your gov status", text: text)
        }
    }

    private func avatar(_ name: String?) -> some View {
        Circle()
            .fill(Brand.card)
            .frame(width: 112, height: 112)
            .overlay {
                if let initial = name?.first {
                    Text(String(initial).uppercased())
                        .font(.system(size: 44, weight: .semibold, design: .rounded))
                        .foregroundStyle(Brand.textSecondary)
                }
            }
            .accessibilityHidden(true)
    }

    private func greeting(_ name: String?) -> String {
        guard let name, !name.isEmpty else { return "Hi" }
        return "Hi \(name)"
    }

    private func message(systemImage: String, title: String, text: String) -> some View {
        VStack(spacing: Spacing.s) {
            Image(systemName: systemImage)
                .font(.system(size: 28))
                .foregroundStyle(Brand.textSecondary)
            Text(title)
                .font(Typo.headline)
                .foregroundStyle(Brand.textPrimary)
            Text(text)
                .font(Typo.footnote)
                .foregroundStyle(Brand.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, Spacing.xxl)
    }

    private var footer: some View {
        VStack(spacing: Spacing.xs) {
            if case .active(let gov) = state {
                Text("IRP-ID: \(gov.irpId)")
                    .font(Typo.callout)
                    .foregroundStyle(Brand.textSecondary)
                    .textSelection(.enabled)
            }
            Text("© \(Self.year) AUTHENTIC. All rights reserved. Use at your own risk.")
                .font(Typo.callout)
                .foregroundStyle(Brand.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, Spacing.m)
                .padding(.vertical, Spacing.s)
                .background(Brand.card.ignoresSafeArea(edges: .bottom))
        }
    }

    private static var year: String { String(Calendar.current.component(.year, from: .now)) }

    private func load() async {
        do {
            if let gov = try await AccountSecurityAPI(session: session).govStatus() {
                state = .active(gov)
            } else {
                state = .denied
            }
        } catch {
            // Keep what Home loaded on a network error; the server still guards every gov request.
            if case .active = state { return }
            state = .failed((error as? LocalizedError)?.errorDescription ?? "Please try again.")
        }
    }
}

/// The design's button: white, lightly rounded, thin border and a soft shadow.
private struct GovConnectButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("Gov Connect")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(Brand.textPrimary)
                .frame(width: 200, height: 58)
                .background(Brand.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Brand.separator, lineWidth: 1))
                .shadow(color: .black.opacity(0.06), radius: 3, y: 1)
        }
        .buttonStyle(PressableStyle())
        .accessibilityHint("Opens government sign-in sites in the Secure Browser")
    }
}

#Preview {
    NavigationStack {
        GovConnectView(initial: GovStatus(status: "active", irpId: "IRP-0042", firstName: "Amina", grantedAt: .now))
    }
    .environment(AuthSession())
}
