import SwiftUI

/// One account as a rounded card: icon + service name, open button, email, code and countdown ring.
struct AccountCard: View {
    let account: Account
    let date: Date
    var onCopy: () -> Void
    var onOpen: () -> Void

    private var remaining: Int { account.secondsRemaining(at: date) }
    private var isExpiring: Bool { remaining <= 5 }
    private var code: String { account.code(at: date) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                ServiceIcon(name: account.displayTitle)
                Text(account.displayTitle)
                    .font(.system(size: 22, weight: .semibold))
                    .lineLimit(1)
                Spacer(minLength: 8)
                Button(action: onOpen) {
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(.primary)
                        .frame(width: 52, height: 52)
                        .background(Color(.systemBackground), in: Circle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Details van \(account.displayTitle)")
            }

            if !account.issuer.isEmpty && !account.name.isEmpty {
                Text(account.name)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .padding(.top, 14)
            }

            HStack(alignment: .center) {
                Text(formatted(code))
                    .font(.system(size: 36, weight: .medium).monospacedDigit())
                    .foregroundStyle(isExpiring ? Color.red : Color.primary)
                    .contentTransition(.numericText())
                    .animation(.default, value: code)
                    .accessibilityLabel(code.map(String.init).joined(separator: " "))
                Spacer()
                CountdownRing(remaining: remaining, period: account.period, isExpiring: isExpiring)
            }
            .padding(.top, 10)
        }
        .padding(20)
        .background(Color(.secondarySystemBackground),
                    in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .onTapGesture(perform: onCopy)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Tik om de code te kopiëren")
        .accessibilityAction(named: "Details", onOpen)
    }

    private func formatted(_ code: String) -> String {
        let middle = code.index(code.startIndex, offsetBy: code.count / 2)
        return String(code[..<middle]) + " " + String(code[middle...])
    }
}

/// Coloured monogram for a service. Real brand logos aren't bundled: they are other
/// companies' trademarks, and fetching them online would reveal which accounts you have.
struct ServiceIcon: View {
    let name: String
    var size: CGFloat = 44

    private static let palette: [Color] = [
        Color(red: 0.95, green: 0.55, blue: 0.13),
        Color(red: 0.26, green: 0.52, blue: 0.96),
        Color(red: 0.86, green: 0.25, blue: 0.40),
        Color(red: 0.20, green: 0.66, blue: 0.47),
        Color(red: 0.55, green: 0.36, blue: 0.90),
        Color(red: 0.12, green: 0.64, blue: 0.78),
        Color(red: 0.93, green: 0.36, blue: 0.27),
        Color(red: 0.35, green: 0.38, blue: 0.45),
    ]

    private var color: Color {
        // Stable across launches (unlike `hashValue`).
        let sum = name.lowercased().unicodeScalars.reduce(0) { $0 &+ Int($1.value) }
        return Self.palette[sum % Self.palette.count]
    }

    private var initial: String {
        name.trimmingCharacters(in: .whitespaces).first.map { String($0).uppercased() } ?? "?"
    }

    var body: some View {
        Text(initial)
            .font(.system(size: size * 0.5, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(
                LinearGradient(colors: [color.opacity(0.85), color], startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            )
            .accessibilityHidden(true)
    }
}

struct CountdownRing: View {
    let remaining: Int
    let period: Int
    let isExpiring: Bool
    var size: CGFloat = 52

    private var tint: Color { isExpiring ? .red : .accentColor }

    var body: some View {
        ZStack {
            Circle()
                .stroke(tint.opacity(0.18), lineWidth: 2)
            Circle()
                .trim(from: 0, to: CGFloat(remaining) / CGFloat(period))
                .stroke(tint, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 1), value: remaining)
            Text("\(remaining)")
                .font(.system(size: 15, weight: .medium).monospacedDigit())
                .foregroundStyle(isExpiring ? Color.red : Color.primary)
        }
        .frame(width: size, height: size)
        .accessibilityLabel("Nog \(remaining) seconden geldig")
    }
}

#Preview {
    let account = Account(issuer: "Verificatie.nl", name: "naam@example.com", secret: Data("12345678901234567890".utf8))
    return AccountCard(account: account, date: .now, onCopy: {}, onOpen: {})
        .padding()
}
