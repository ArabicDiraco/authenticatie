import SwiftUI

// Reusable house-style components. New screens should build from these.

/// Full-width primary action.
struct PillButton: View {
    enum Style {
        /// Navy fill, white label.
        case primary
        /// Light grey fill, for a second action next to a primary one.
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
            .background(background, in: RoundedRectangle(cornerRadius: Radius.button, style: .continuous))
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(RoundedRectangle(cornerRadius: Radius.button, style: .continuous))
        }
        .buttonStyle(PressableStyle())
        .disabled(!isEnabled || isLoading)
        .animation(Motion.standard, value: isEnabled)
    }

    private var foreground: Color {
        switch style {
        case .primary: Brand.onPrimary
        case .secondary: Brand.textPrimary
        case .destructive: Brand.pureWhite
        }
    }

    private var background: Color {
        switch style {
        case .primary: Brand.primary
        case .secondary: Brand.surfaceMuted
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
        let border: Color = hasError ? Brand.danger : (isCurrent ? Brand.interactive : Brand.separator)

        return Text(character)
            .font(Typo.codeDigit)
            .foregroundStyle(hasError ? Brand.danger : Brand.textPrimary)
            .frame(maxWidth: .infinity)
            .frame(height: Size.codeBoxHeight)
            .background(
                RoundedRectangle(cornerRadius: Radius.field, style: .continuous)
                    .fill(isFilled ? Brand.surface : Brand.surfaceMuted)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Radius.field, style: .continuous)
                    .strokeBorder(border, lineWidth: isCurrent || hasError ? 2 : 1)
            )
            .scaleEffect(isFilled ? 1 : 0.97)
            .animation(Motion.pop, value: isFilled)
            .animation(Motion.quick, value: isCurrent)
    }
}

/// Green "verified" disc, used only after a verification genuinely succeeded.
struct VerifiedBadge: View {
    var size: CGFloat = 160

    var body: some View {
        ZStack {
            Circle()
                .fill(Brand.successSoft)
                .frame(width: size * 1.35, height: size * 1.35)
            Circle()
                .fill(Brand.success)
            Image(systemName: "checkmark")
                .font(.system(size: size * 0.42, weight: .bold))
                .foregroundStyle(Brand.onSuccess)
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
        case .secure: Brand.successText
        case .neutral: Brand.textSecondary
        case .warning: Brand.warning
        }
    }

    private var background: Color {
        switch kind {
        case .secure: Brand.successSoft
        case .neutral: Brand.surfaceMuted
        case .warning: Brand.warningSoft
        }
    }
}

/// Section title with an optional trailing action ("See all").
struct SectionHeader: View {
    let title: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(Typo.headline)
                .foregroundStyle(Brand.textPrimary)
            Spacer()
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(Typo.footnote.weight(.semibold))
                    .foregroundStyle(Brand.interactive)
            }
        }
        .accessibilityAddTraits(.isHeader)
    }
}

/// Grey rounded search field.
struct SearchField: View {
    @Binding var text: String
    var prompt = "Search"

    var body: some View {
        HStack(spacing: Spacing.xs) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Brand.textSecondary)
            TextField("", text: $text, prompt: Text(prompt).foregroundStyle(Brand.textSecondary))
                .font(Typo.body)
                .foregroundStyle(Brand.textPrimary)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Brand.textSecondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, Spacing.s)
        .frame(height: 44)
        .background(Brand.surfaceMuted, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// SF Symbol on a soft rounded square, for list rows.
struct IconTile: View {
    enum Tone { case neutral, success, warning, danger }

    let systemImage: String
    var tone: Tone = .neutral
    var size: CGFloat = Size.rowIcon

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(foreground)
            .frame(width: size, height: size)
            .background(background, in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
            .accessibilityHidden(true)
    }

    private var foreground: Color {
        switch tone {
        case .neutral: Brand.textPrimary
        case .success: Brand.successText
        case .warning: Brand.warning
        case .danger: Brand.danger
        }
    }

    private var background: Color {
        switch tone {
        case .neutral: Brand.surfaceMuted
        case .success: Brand.successSoft
        case .warning: Brand.warningSoft
        case .danger: Brand.dangerSoft
        }
    }
}

/// Icon, title, subtitle and trailing content: the basic row of every card list.
struct InfoRow<Trailing: View>: View {
    let systemImage: String
    var tone: IconTile.Tone = .neutral
    let title: String
    var subtitle: String?
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: Spacing.s) {
            IconTile(systemImage: systemImage, tone: tone)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(Typo.callout.weight(.semibold))
                    .foregroundStyle(Brand.textPrimary)
                if let subtitle {
                    Text(subtitle)
                        .font(Typo.footnote)
                        .foregroundStyle(Brand.textSecondary)
                }
            }
            Spacer(minLength: Spacing.xs)
            trailing()
        }
        .padding(.vertical, Spacing.s)
        .accessibilityElement(children: .combine)
    }
}

extension InfoRow where Trailing == EmptyView {
    init(systemImage: String, tone: IconTile.Tone = .neutral, title: String, subtitle: String? = nil) {
        self.init(systemImage: systemImage, tone: tone, title: title, subtitle: subtitle) { EmptyView() }
    }
}
