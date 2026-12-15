import SwiftUI

/// Launch presentation: white (near-black in dark mode), centred wordmark, minimal loading indicator.
struct SplashView: View {
    @State private var appeared = false
    @State private var pulse = false

    var body: some View {
        ZStack {
            Brand.background.ignoresSafeArea()

            VStack(spacing: Spacing.xxl) {
                VStack(spacing: Spacing.s) {
                    BrandLogo()
                    Text("Verify. Trust. Secure.")
                        .font(Typo.footnote.weight(.medium))
                        .tracking(1)
                        .foregroundStyle(Brand.textSecondary)
                }
                .scaleEffect(appeared ? 1 : 0.96)
                .opacity(appeared ? 1 : 0)

                // Three dots that brighten in turn.
                HStack(spacing: Spacing.xs) {
                    ForEach(0..<3, id: \.self) { index in
                        Circle()
                            .fill(Brand.textPrimary)
                            .frame(width: 5, height: 5)
                            .opacity(pulse ? 0.8 : 0.15)
                            .animation(.easeInOut(duration: 0.6)
                                .repeatForever()
                                .delay(Double(index) * 0.2), value: pulse)
                    }
                }
                .opacity(appeared ? 1 : 0)
                .accessibilityHidden(true)
            }
        }
        .onAppear {
            withAnimation(Motion.entrance) { appeared = true }
            pulse = true
        }
    }
}

#Preview {
    SplashView()
}
