import SwiftUI

/// Launch presentation: Deep Indigo, centred logo, minimal loading indicator.
struct SplashView: View {
    @State private var appeared = false
    @State private var pulse = false

    var body: some View {
        ZStack {
            Brand.deepIndigo.ignoresSafeArea()

            VStack(spacing: Spacing.xxl) {
                VStack(spacing: Spacing.s) {
                    BrandLogo()
                    Text("Verify. Trust. Secure.")
                        .font(Typo.footnote.weight(.medium))
                        .tracking(1)
                        .foregroundStyle(Brand.electricGreen)
                }
                .scaleEffect(appeared ? 1 : 0.92)
                .opacity(appeared ? 1 : 0)

                // Three dots that brighten in turn.
                HStack(spacing: Spacing.xs) {
                    ForEach(0..<3, id: \.self) { index in
                        Circle()
                            .fill(Brand.electricGreen)
                            .frame(width: 6, height: 6)
                            .opacity(pulse ? 1 : 0.25)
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
