import SwiftUI

extension Color {
    /// The deep green from the design.
    static let brand = Color(red: 0.216, green: 0.478, blue: 0.369)
}

/// Full-width capsule button used across the sign-in screens.
struct PillButton: View {
    enum Style {
        case filled     // green with white text
        case inverted   // white with green text (on the green success screen)
    }

    let title: String
    var style: Style = .filled
    var isEnabled = true
    var isLoading = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Text(title)
                    .opacity(isLoading ? 0 : 1)
                if isLoading {
                    ProgressView()
                        .tint(foreground)
                }
            }
            .font(.headline)
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(background, in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled || isLoading)
        .animation(.easeInOut(duration: 0.2), value: isEnabled)
    }

    private var foreground: Color {
        switch style {
        case .filled: .white.opacity(isEnabled ? 1 : 0.85)
        case .inverted: .brand
        }
    }

    private var background: Color {
        switch style {
        case .filled: isEnabled ? .brand : .brand.opacity(0.55)
        case .inverted: .white
        }
    }
}

/// Square checkbox with a label, as on the email screen.
struct CheckboxRow: View {
    @Binding var isOn: Bool
    let label: String

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            HStack(alignment: .center, spacing: 12) {
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(isOn ? Color.brand : Color.secondary.opacity(0.35), lineWidth: 1.5)
                    .background(RoundedRectangle(cornerRadius: 6).fill(isOn ? Color.brand : .clear))
                    .overlay {
                        if isOn {
                            Image(systemName: "checkmark")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(.white)
                        }
                    }
                    .frame(width: 22, height: 22)
                Text(label)
                    .font(.footnote)
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Six boxes for a one-time code. Backed by a hidden text field so paste and
/// iOS "From Mail" autofill (`.oneTimeCode`) both work.
struct OneTimeCodeField: View {
    @Binding var code: String
    var length = AuthConfig.codeLength
    var hasError = false

    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 10) {
            ForEach(0..<length, id: \.self) { index in
                box(at: index)
            }
        }
        .background {
            TextField("", text: $code)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .focused($isFocused)
                .opacity(0.02)
                .accessibilityLabel("Verification code")
        }
        .contentShape(Rectangle())
        .onTapGesture { isFocused = true }
        .onAppear { isFocused = true }
        .onChange(of: code) { _, newValue in
            let digits = String(newValue.filter(\.isNumber).prefix(length))
            if digits != newValue { code = digits }
        }
    }

    private func box(at index: Int) -> some View {
        let characters = Array(code)
        let character = index < characters.count ? String(characters[index]) : ""
        let isFilled = !character.isEmpty
        let isCurrent = isFocused && index == characters.count && index < length

        return Text(character)
            .font(.system(size: 26, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 60)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isFilled ? (hasError ? Color.red : Color.brand) : Color(.systemGray6))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.brand, lineWidth: isCurrent ? 2 : 0)
            )
            .shadow(color: isFilled ? (hasError ? Color.red : Color.brand).opacity(0.3) : .clear,
                    radius: 8, y: 4)
            .scaleEffect(isFilled ? 1 : 0.96)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: isFilled)
            .animation(.easeOut(duration: 0.15), value: isCurrent)
    }
}
