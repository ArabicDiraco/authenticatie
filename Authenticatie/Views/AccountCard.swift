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
                    .font(Typo.title2)
                    .foregroundStyle(Brand.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Button(action: onOpen) {
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Brand.textPrimary)
                        .frame(width: Size.iconButton, height: Size.iconButton)
                        .background(Brand.surfaceMuted, in: Circle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Details van \(account.displayTitle)")
            }

            if !account.issuer.isEmpty && !account.name.isEmpty {
                Text(account.name)
                    .font(Typo.footnote)
                    .foregroundStyle(Brand.textSecondary)
                    .lineLimit(1)
                    .padding(.top, Spacing.s)
            }

            HStack(alignment: .center) {
                Text(formatted(code))
                    .font(Typo.code)
                    .foregroundStyle(isExpiring ? Brand.danger : Brand.textPrimary)
                    .contentTransition(.numericText())
                    .animation(.default, value: code)
                    .accessibilityLabel(code.map(String.init).joined(separator: " "))
                Spacer()
                CountdownRing(remaining: remaining, period: account.period, isExpiring: isExpiring)
            }
            .padding(.top, Spacing.xs)
        }
        .padding(Spacing.l)
        .cardStyle()
        .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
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

/// Indigo monogram for a service (house style: no random accent colours). Real brand logos aren't bundled: they are other
/// companies' trademarks, and fetching them online would reveal which accounts you have.
struct ServiceIcon: View {
    let name: String
    var size: CGFloat = Size.serviceIcon

    private var initial: String {
        name.trimmingCharacters(in: .whitespaces).first.map { String($0).uppercased() } ?? "?"
    }

    var body: some View {
        Text(initial)
            .font(.system(size: size * 0.5, weight: .bold, design: .rounded))
            .foregroundStyle(Brand.pureWhite)
            .frame(width: size, height: size)
            .background(Brand.deepIndigo, in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                    .strokeBorder(Brand.pureWhite.opacity(0.12), lineWidth: 1)
            )
            .accessibilityHidden(true)
    }
}

struct CountdownRing: View {
    let remaining: Int
    let period: Int
    let isExpiring: Bool
    var size: CGFloat = 52

    private var tint: Color { isExpiring ? Brand.danger : Brand.success }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Brand.separator, lineWidth: 2)
            Circle()
                .trim(from: 0, to: CGFloat(remaining) / CGFloat(period))
                .stroke(tint, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 1), value: remaining)
            Text("\(remaining)")
                .font(.system(size: 15, weight: .medium).monospacedDigit())
                .foregroundStyle(isExpiring ? Brand.danger : Brand.textPrimary)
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
