import SwiftUI

/// One account: logo tile, service and account name, copy button, large code and a small countdown ring.
/// Tapping the card opens the details; the copy button copies the current code.
struct AccountCard: View {
    let account: Account
    let date: Date
    var onCopy: () -> Void
    var onOpen: () -> Void

    private var remaining: Int { account.secondsRemaining(at: date) }
    private var isExpiring: Bool { remaining <= 5 }
    private var code: String { account.code(at: date) }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack(alignment: .top, spacing: Spacing.s) {
                ServiceIcon(name: account.displayTitle, size: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text(account.displayTitle)
                        .font(Typo.callout.weight(.semibold))
                        .foregroundStyle(Brand.textPrimary)
                        .lineLimit(1)
                    if !account.issuer.isEmpty && !account.name.isEmpty {
                        Text(account.name)
                            .font(Typo.footnote)
                            .foregroundStyle(Brand.textSecondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: Spacing.xs)
                CountdownRing(remaining: remaining, period: account.period, isExpiring: isExpiring, size: 32)
            }

            HStack(alignment: .lastTextBaseline) {
                Text(formatted(code))
                    .font(Typo.code)
                    .foregroundStyle(isExpiring ? Brand.danger : Brand.textPrimary)
                    .contentTransition(.numericText())
                    .animation(.default, value: code)
                    .accessibilityLabel(code.map(String.init).joined(separator: " "))
                Spacer()
                Button(action: onCopy) {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 17, weight: .regular))
                        .foregroundStyle(Brand.textSecondary)
                        .frame(width: 40, height: 40)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Copy code for \(account.displayTitle)")
            }
        }
        .padding(.horizontal, Spacing.m)
        .padding(.top, Spacing.m)
        .padding(.bottom, Spacing.xs)
        .cardStyle()
        .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .onTapGesture(perform: onOpen)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the account details")
        .accessibilityAction(named: "Copy code", onCopy)
    }

    private func formatted(_ code: String) -> String {
        let middle = code.index(code.startIndex, offsetBy: code.count / 2)
        return String(code[..<middle]) + " " + String(code[middle...])
    }
}

/// Monogram tile for a service. Real brand logos aren't bundled: they are other companies'
/// trademarks, and fetching them online would reveal which accounts you have.
struct ServiceIcon: View {
    let name: String
    var size: CGFloat = Size.serviceIcon

    private var initial: String {
        name.trimmingCharacters(in: .whitespaces).first.map { String($0).uppercased() } ?? "?"
    }

    var body: some View {
        Text(initial)
            .font(.system(size: size * 0.45, weight: .semibold, design: .rounded))
            .foregroundStyle(Brand.textPrimary)
            .frame(width: size, height: size)
            .background(Brand.surface, in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                    .strokeBorder(Brand.separator, lineWidth: 1)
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
                .stroke(Brand.separator, lineWidth: 3)
            Circle()
                .trim(from: 0, to: CGFloat(remaining) / CGFloat(period))
                .stroke(tint, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 1), value: remaining)
            Text("\(remaining)")
                .font(.system(size: size * 0.32, weight: .medium).monospacedDigit())
                .foregroundStyle(isExpiring ? Brand.danger : Brand.successText)
        }
        .frame(width: size, height: size)
        .accessibilityLabel("\(remaining) seconds left")
    }
}

#Preview {
    let account = Account(issuer: "Arabic Diraco", name: "name@example.com", secret: Data("12345678901234567890".utf8))
    return AccountCard(account: account, date: .now, onCopy: {}, onOpen: {})
        .padding()
}
