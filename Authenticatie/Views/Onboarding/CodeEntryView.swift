import SwiftUI
import UIKit

/// Screen 2: "Verify your email" — enter the 6-digit code that was emailed.
struct CodeEntryView: View {
    let email: String
    var onVerified: (AuthTokens) -> Void

    @Environment(AuthSession.self) private var session
    @Environment(\.openURL) private var openURL

    @State private var code = ""
    @State private var isVerifying = false
    @State private var errorMessage: String?
    @State private var resendAvailableAt = Date.now.addingTimeInterval(AuthConfig.resendCooldown)
    @State private var isResending = false
    @State private var resentNotice = false
    @State private var debugCode: String?

    private var isComplete: Bool { code.count == AuthConfig.codeLength }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Verify your email")
                .font(.system(size: 28, weight: .bold))
                .padding(.top, 8)

            Text("Please check your inbox and enter the \(AuthConfig.codeLength)-digit code we’ve just sent to:")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(.top, 12)

            HStack {
                Text(email)
                    .font(.body.weight(.medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 12)
                resendButton
            }
            .padding(.top, 20)

            OneTimeCodeField(code: $code, hasError: errorMessage != nil)
                .padding(.top, 32)
                .disabled(isVerifying)
                .onChange(of: code) { _, newValue in
                    if !newValue.isEmpty {
                        errorMessage = nil
                        resentNotice = false
                    }
                    if newValue.count == AuthConfig.codeLength { verify() }
                }

            Group {
                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.circle")
                        .foregroundStyle(.red)
                } else if resentNotice {
                    Label("A new code is on its way.", systemImage: "paperplane")
                        .foregroundStyle(Color.brand)
                }
            }
            .font(.footnote)
            .padding(.top, 12)

            #if DEBUG
            if let debugCode {
                Text("Development build — code: \(debugCode)")
                    .font(.caption.monospaced())
                    .foregroundStyle(.orange)
                    .padding(.top, 8)
            }
            #endif

            Spacer()

            Button("Open email") {
                if let url = URL(string: "message://") { openURL(url) }
            }
            .font(.headline)
            .foregroundStyle(Color.brand)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 20)

            PillButton(title: "Verify", isEnabled: isComplete, isLoading: isVerifying, action: verify)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 12)
        .navigationBarTitleDisplayMode(.inline)
        .task { await refreshDebugCode() }
    }

    private var resendButton: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = Int(resendAvailableAt.timeIntervalSince(context.date).rounded(.up))
            Button {
                resend()
            } label: {
                if isResending {
                    ProgressView().tint(Color.brand)
                } else if remaining > 0 {
                    Text("Resend in \(remaining)s")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                } else {
                    Text("Resend it")
                        .foregroundStyle(Color.brand)
                }
            }
            .font(.subheadline.weight(.semibold))
            .disabled(remaining > 0 || isResending)
        }
    }

    private func verify() {
        guard isComplete, !isVerifying else { return }
        isVerifying = true
        Task {
            defer { isVerifying = false }
            do {
                let tokens = try await session.service.verify(email: email, code: code)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                onVerified(tokens)
            } catch {
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                errorMessage = (error as? EmailAuthError)?.errorDescription ?? EmailAuthError.server.errorDescription
                code = ""
            }
        }
    }

    private func resend() {
        isResending = true
        errorMessage = nil
        Task {
            defer { isResending = false }
            do {
                try await session.service.sendCode(to: email, preferEmailContact: false)
                resendAvailableAt = .now.addingTimeInterval(AuthConfig.resendCooldown)
                resentNotice = true
                code = ""
                await refreshDebugCode()
            } catch {
                errorMessage = (error as? EmailAuthError)?.errorDescription ?? EmailAuthError.server.errorDescription
            }
        }
    }

    private func refreshDebugCode() async {
        debugCode = await session.service.debugCode(for: email)
    }
}
