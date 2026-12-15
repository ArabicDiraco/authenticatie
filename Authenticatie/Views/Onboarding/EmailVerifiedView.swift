import SwiftUI

/// Screen 3: green "Email verified" confirmation.
struct EmailVerifiedView: View {
    var onContinue: () -> Void

    @State private var appeared = false

    var body: some View {
        ZStack {
            Color.brand.ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer()

                CheckBadge()
                    .scaleEffect(appeared ? 1 : 0.4)
                    .opacity(appeared ? 1 : 0)

                Text("Email verified")
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                    .padding(.top, 48)

                Text("Your email address has been verified successfully")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.9))
                    .multilineTextAlignment(.center)
                    .padding(.top, 8)

                Spacer()
                Spacer()

                PillButton(title: "Continue", style: .inverted, action: onContinue)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
        }
        .navigationBarBackButtonHidden()
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.6).delay(0.1)) {
                appeared = true
            }
        }
    }
}

/// Glossy green check, in the spirit of the 3D badge in the design.
private struct CheckBadge: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(colors: [Color(red: 0.42, green: 0.80, blue: 0.40),
                                            Color(red: 0.22, green: 0.62, blue: 0.27)],
                                   center: UnitPoint(x: 0.35, y: 0.3),
                                   startRadius: 10, endRadius: 120)
                )
                .overlay(
                    Circle()
                        .strokeBorder(.white.opacity(0.35), lineWidth: 2)
                )
                .shadow(color: .black.opacity(0.25), radius: 18, y: 12)

            Image(systemName: "checkmark")
                .font(.system(size: 82, weight: .heavy))
                .foregroundStyle(
                    LinearGradient(colors: [.white, Color(white: 0.85)], startPoint: .top, endPoint: .bottom)
                )
                .shadow(color: .black.opacity(0.25), radius: 4, y: 4)
        }
        .frame(width: 190, height: 190)
        .accessibilityHidden(true)
    }
}

#Preview {
    EmailVerifiedView {}
}
