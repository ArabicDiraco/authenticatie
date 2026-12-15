#if canImport(SwiftUI) && os(iOS)
import SwiftUI

/// Drop-in "Log in with AUTHENTIC" button for the Diro app (or any app of a registered service).
///
///     AuthenticLoginButton(client: client) { outcome in
///         if outcome == .approved { await session.finishAuthenticLogin() }  // ask YOUR backend for the session
///     }
///     .onOpenURL { url in _ = AuthenticLink.returnHint(from: url) }  // optional: just wakes the polling
///
/// Tap → your backend creates the request → AUTHENTIC opens and the user approves with Face ID →
/// AUTHENTIC returns to your return URL → this button sees the final status from your backend.
public struct AuthenticLoginButton: View {
    public enum Outcome: Equatable, Sendable { case approved, rejected, expired }

    private let client: AuthenticLoginClient
    private let title: String
    private let onFinish: (Outcome) async -> Void

    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var started: AuthenticLoginClient.Started?
    @State private var working = false
    @State private var message: String?
    @State private var pollTask: Task<Void, Never>?

    public init(client: AuthenticLoginClient, title: String = "Log in with AUTHENTIC",
                onFinish: @escaping (Outcome) async -> Void) {
        self.client = client
        self.title = title
        self.onFinish = onFinish
    }

    public var body: some View {
        VStack(spacing: 10) {
            Button(action: start) {
                HStack(spacing: 10) {
                    if working {
                        ProgressView().tint(.white)
                    } else {
                        AuthenticMark()
                    }
                    Text(started == nil ? title : "Open AUTHENTIC")
                        .font(.system(size: 16, weight: .semibold))
                }
                .frame(maxWidth: .infinity, minHeight: 48)
                .foregroundStyle(.white)
                .background(Color(red: 0x11 / 255, green: 0x2E / 255, blue: 0x40 / 255),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(working)
            .accessibilityLabel(title)

            if let started {
                Text("Check that AUTHENTIC shows \(started.displayCode)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if let message {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
            }
        }
        .onChange(of: scenePhase) { phase in
            // Coming back from AUTHENTIC: check right away.
            if phase == .active, let started { poll(started.id, immediately: true) }
        }
        .onDisappear { pollTask?.cancel() }
    }

    private func start() {
        if let started { open(started.appLink); return }
        working = true
        message = nil
        Task {
            defer { working = false }
            do {
                let request = try await client.start()
                started = request
                open(request.appLink)
                poll(request.id, immediately: false)
            } catch {
                message = (error as? LocalizedError)?.errorDescription ?? "Couldn't start the login."
            }
        }
    }

    private func open(_ link: URL) {
        openURL(link) { accepted in
            if !accepted { message = AuthenticLoginError.appNotInstalled.errorDescription }
        }
    }

    private func poll(_ id: String, immediately: Bool) {
        pollTask?.cancel()
        pollTask = Task {
            if !immediately { try? await Task.sleep(nanoseconds: 1_500_000_000) }
            while !Task.isCancelled {
                if let status = try? await client.status(of: id), status.status.isFinal {
                    started = nil
                    let outcome: Outcome = switch status.status {
                    case .approved: .approved
                    case .rejected: .rejected
                    default: .expired
                    }
                    if outcome == .rejected { message = "The login was rejected in AUTHENTIC." }
                    if outcome == .expired { message = "The request expired. Try again." }
                    await onFinish(outcome)
                    return
                }
                try? await Task.sleep(nanoseconds: 1_500_000_000)
            }
        }
    }
}

/// White rounded "A" with a green dot, as on the web button.
struct AuthenticMark: View {
    var body: some View {
        Text("A")
            .font(.system(size: 14, weight: .heavy))
            .foregroundStyle(Color(red: 0x11 / 255, green: 0x2E / 255, blue: 0x40 / 255))
            .frame(width: 22, height: 22)
            .background(.white, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(alignment: .bottomTrailing) {
                Circle()
                    .fill(Color(red: 0, green: 0xC9 / 255, blue: 0x85 / 255))
                    .frame(width: 9, height: 9)
                    .offset(x: 3, y: 3)
            }
            .accessibilityHidden(true)
    }
}
#endif
