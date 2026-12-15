import SwiftUI

// Reusable house-style components. New screens should build from these.

/// Full-width primary action.
struct PillButton: View {
    enum Style {
        /// Electric Green with indigo label: the primary action on any background.
        case primary
        /// Outlined, for a second action next to a primary one.
        case secondary
        /// Red: destructive actions and denials only.
        case destructive
    }

    let title: String
    var style: Style = .primary
    var systemImage: String?
    var isEnabled = true
    var isLoading = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Label {
                    Text(title)
                } icon: {
                    if let systemImage { Image(systemName: systemImage) }
                }
                .labelStyle(.titleAndIcon)
                .opacity(isLoading ? 0 : 1)

                if isLoading {
                    ProgressView().tint(foreground)
                }
            }
            .font(Typo.headline)
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity)
            .frame(height: Size.buttonHeight)
            .background(background, in: Capsule())
            .overlay {
                if style == .secondary {
                    Capsule().strokeBorder(Brand.separator, lineWidth: 1.5)
                }
            }
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .disabled(!isEnabled || isLoading)
        .animation(Motion.standard, value: isEnabled)
    }

    private var foreground: Color {
        switch style {
        case .primary: Brand.onSuccess
        case .secondary: Brand.textPrimary
        case .destructive: Brand.pureWhite
        }
    }

    private var background: Color {
        switch style {
        case .primary: Brand.electricGreen
        case .secondary: .clear
        case .destructive: Brand.danger
        }
    }
}

/// Slight press-down with a light haptic.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Motion.quick, value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, pressed in pressed }
    }
}

/// Text link in the interactive colour.
struct LinkButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(title, action: action)
            .font(Typo.headline)
            .foregroundStyle(Brand.interactive)
    }
}

/// Labelled text field with a premium focus state.
struct BrandTextField: View {
    let label: String
    @Binding var text: String
    var prompt: String = ""
    var focus: FocusState<Bool>.Binding
    var hasError = false

    private var isFocused: Bool { focus.wrappedValue }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(label)
                .font(Typo.footnote.weight(.medium))
                .foregroundStyle(Brand.textSecondary)
            TextField("", text: $text, prompt: Text(prompt).foregroundStyle(Brand.textSecondary.opacity(0.7)))
                .font(Typo.body)
                .foregroundStyle(Brand.textPrimary)
                .focused(focus)
                .padding(.horizontal, Spacing.m)
                .frame(height: Size.fieldHeight)
                .background(Brand.surface, in: RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: Radius.field, style: .continuous)
                        .strokeBorder(borderColor, lineWidth: isFocused || hasError ? 1.5 : 1)
                )
                .animation(Motion.quick, value: isFocused)
        }
    }

    private var borderColor: Color {
        if hasError { return Brand.danger }
        return isFocused ? Brand.interactive : Brand.separator
    }
}

/// Square checkbox with a label.
struct CheckboxRow: View {
    @Binding var isOn: Bool
    let label: String

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            HStack(alignment: .center, spacing: Spacing.s) {
                RoundedRectangle(cornerRadius: Radius.checkbox, style: .continuous)
                    .strokeBorder(isOn ? Brand.interactive : Brand.separator, lineWidth: 1.5)
                    .background(RoundedRectangle(cornerRadius: Radius.checkbox, style: .continuous)
                        .fill(isOn ? Brand.interactive : Brand.surface))
                    .overlay {
                        if isOn {
                            Image(systemName: "checkmark")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(Brand.onInteractive)
                        }
                    }
                    .frame(width: 22, height: 22)
                Text(label)
                    .font(Typo.footnote)
                    .foregroundStyle(Brand.textPrimary)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: isOn)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Boxes for a one-time code. Backed by a hidden text field so paste and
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
        .sensoryFeedback(.selection, trigger: code.count)
    }

    private func box(at index: Int) -> some View {
        let characters = Array(code)
        let character = index < characters.count ? String(characters[index]) : ""
        let isFilled = !character.isEmpty
        let isCurrent = isFocused && index == characters.count && index < length
        let fill = hasError ? Brand.danger : Brand.interactive

        return Text(character)
            .font(Typo.codeDigit)
            .foregroundStyle(hasError ? Brand.pureWhite : Brand.onInteractive)
            .frame(maxWidth: .infinity)
            .frame(height: Size.codeBoxHeight)
            .background(
                RoundedRectangle(cornerRadius: Radius.field, style: .continuous)
                    .fill(isFilled ? fill : Brand.surface)
            )
            .overlay(
                // Empty boxes are white with a hairline so they stand out on the light background.
                RoundedRectangle(cornerRadius: Radius.field, style: .continuous)
                    .strokeBorder(isCurrent ? Brand.interactive : Brand.separator,
                                  lineWidth: isCurrent ? 2 : (isFilled ? 0 : 1))
            )
            .shadow(color: isFilled ? fill.opacity(0.25) : .clear, radius: 8, y: 4)
            .scaleEffect(isFilled ? 1 : 0.96)
            .animation(Motion.pop, value: isFilled)
            .animation(Motion.quick, value: isCurrent)
    }
}

/// Green "verified" disc with an indigo check, used for successful verification.
struct VerifiedBadge: View {
    var size: CGFloat = 160

    var body: some View {
        ZStack {
            Circle()
                .fill(Brand.electricGreen.opacity(0.14))
                .frame(width: size * 1.35, height: size * 1.35)
            Circle()
                .fill(Brand.electricGreen)
                .shadow(color: Brand.electricGreen.opacity(0.35), radius: 24, y: 8)
            Image(systemName: "checkmark")
                .font(.system(size: size * 0.42, weight: .heavy))
                .foregroundStyle(Brand.darkIndigo)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Small rounded status pill: green for secure, neutral for inactive, red for warnings.
struct StatusPill: View {
    enum Kind { case secure, neutral, warning }

    let text: String
    var kind: Kind = .secure

    var body: some View {
        Label(text, systemImage: icon)
            .font(Typo.caption)
            .foregroundStyle(foreground)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(background, in: Capsule())
    }

    private var icon: String {
        switch kind {
        case .secure: "checkmark.shield.fill"
        case .neutral: "circle"
        case .warning: "exclamationmark.triangle.fill"
        }
    }

    private var foreground: Color {
        switch kind {
        case .secure: Brand.textPrimary
        case .neutral: Brand.textSecondary
        case .warning: Brand.danger
        }
    }

    private var background: Color {
        switch kind {
        case .secure: Brand.electricGreen.opacity(0.22)
        case .neutral: Brand.surfaceMuted
        case .warning: Brand.danger.opacity(0.12)
        }
    }
}
