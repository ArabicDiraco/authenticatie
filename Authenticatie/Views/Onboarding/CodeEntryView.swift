import SwiftUI
import UIKit

/// Screen 2: "Verify your email" — enter the 6-digit code that was emailed.
struct CodeEntryView: View {
    let email: String
    var onVerified: (EmailVerification) -> Void

    @Environment(AuthSession.self) private var session
    @Environment(\.openURL) private var openURL

    @State private var code = ""
    @State private var isVerifying = false
    @State private var errorMessage: String?
    @State private var resendAvailableAt = Date.now.addingTimeInterval(AuthConfig.resendCooldown)
    @State private var isResending = false
    @State private var resentNotice = false
    @State private var debugCode: String?
    @State private var shakes = 0

    private var isComplete: Bool { code.count == AuthConfig.codeLength }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Verify your email")
                .font(Typo.title)
                .foregroundStyle(Brand.textPrimary)
                .padding(.top, 8)

            Text("Please check your inbox and enter the \(AuthConfig.codeLength)-digit code we’ve just sent to:")
                .font(Typo.callout)
                .foregroundStyle(Brand.textSecondary)
                .padding(.top, Spacing.s)

            Text(email)
                .font(Typo.headline)
                .foregroundStyle(Brand.textPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
                .padding(.top, 4)

            OneTimeCodeField(code: $code, hasError: errorMessage != nil)
                .modifier(Shake(trigger: shakes))
                .animation(.linear(duration: 0.4), value: shakes)
                .padding(.top, 40)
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
                        .foregroundStyle(Brand.danger)
                } else if resentNotice {
                    Label("A new code is on its way.", systemImage: "paperplane")
                        .foregroundStyle(Brand.interactive)
                }
            }
            .font(.footnote)
            .frame(maxWidth: .infinity)
            .multilineTextAlignment(.center)
            .padding(.top, 16)

            VStack(spacing: 4) {
                Text("Didn’t receive a code?")
                    .font(.footnote)
                    .foregroundStyle(Brand.textSecondary)
                resendButton
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 28)

            #if DEBUG
            if let debugCode {
                Text("Development build — code: \(debugCode)")
                    .font(.caption.monospaced())
                    .foregroundStyle(.orange)
                    .padding(.top, 8)
            }
            #endif

            Spacer()

            LinkButton(title: "Open email") {
                if let url = URL(string: "message://") { openURL(url) }
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, Spacing.l)

            PillButton(title: "Verify", isEnabled: isComplete, isLoading: isVerifying, action: verify)
        }
        .padding(.horizontal, Spacing.screen)
        .padding(.bottom, Spacing.s)
        .background(Brand.background.ignoresSafeArea())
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
                    ProgressView().tint(Brand.interactive)
                } else if remaining > 0 {
                    Text("Resend a new code in \(remaining)s")
                        .foregroundStyle(Brand.textSecondary)
                        .monospacedDigit()
                } else {
                    Text("Resend a new code")
                        .foregroundStyle(Brand.interactive)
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
                let result = try await session.service.verify(email: email, code: code)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                onVerified(result)
            } catch {
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                errorMessage = (error as? EmailAuthError)?.errorDescription ?? EmailAuthError.server.errorDescription
                shakes += 1
                // Leave the red boxes visible for a moment, then clear for a new attempt.
                try? await Task.sleep(for: .milliseconds(700))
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

/// Horizontal shake used when a code is wrong.
private struct Shake: GeometryEffect {
    var animatableData: CGFloat

    init(trigger: Int) {
        animatableData = CGFloat(trigger)
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 10 * sin(animatableData * .pi * 4), y: 0))
    }
}
