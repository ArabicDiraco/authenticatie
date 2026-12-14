import SwiftUI

struct AccountRow: View {
    let account: Account
    let date: Date

    private var remaining: Int { account.secondsRemaining(at: date) }
    private var isExpiring: Bool { remaining <= 5 }

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(account.displayTitle)
                    .font(.headline)
                if !account.issuer.isEmpty && !account.name.isEmpty {
                    Text(account.name)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Text(formatted(account.code(at: date)))
                    .font(.system(size: 34, weight: .semibold, design: .monospaced))
                    .foregroundStyle(isExpiring ? Color.red : Color.accentColor)
                    .contentTransition(.numericText())
                    .accessibilityLabel(account.code(at: date).map(String.init).joined(separator: " "))
            }

            Spacer()

            CountdownRing(remaining: remaining, period: account.period, isExpiring: isExpiring)
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .accessibilityHint("Tik om de code te kopiëren")
    }

    private func formatted(_ code: String) -> String {
        let middle = code.index(code.startIndex, offsetBy: code.count / 2)
        return String(code[..<middle]) + " " + String(code[middle...])
    }
}

private struct CountdownRing: View {
    let remaining: Int
    let period: Int
    let isExpiring: Bool

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.secondary.opacity(0.2), lineWidth: 4)
            Circle()
                .trim(from: 0, to: CGFloat(remaining) / CGFloat(period))
                .stroke(isExpiring ? Color.red : Color.accentColor,
                        style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 1), value: remaining)
            Text("\(remaining)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .frame(width: 36, height: 36)
        .accessibilityLabel("Nog \(remaining) seconden geldig")
    }
}
