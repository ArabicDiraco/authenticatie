import AVFoundation
import SwiftUI

// Reusable house-style components. New screens should build from these.

/// Full-width primary action.
struct PillButton: View {
    enum Style {
        /// Navy fill, white label.
        case primary
        /// Light-blue capsule with a navy label ("Withdraw" in Diro): the second action next to a primary one.
        case secondary
        /// Red: destructive actions and denials only.
        case destructive
        /// White capsule with a grey border ("Send abroad" in Diro).
        case outline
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
                if style == .outline {
                    Capsule().strokeBorder(Color(light: 0xD5DADD, dark: 0x2F353C), lineWidth: 1)
                }
            }
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .disabled(!isEnabled || isLoading)
        .animation(Motion.standard, value: isEnabled)
    }

    private var foreground: Color {
        switch style {
        case .primary: Brand.onPrimary
        case .secondary: Brand.onTonal
        case .outline: Brand.primary
        case .destructive: Brand.pureWhite
        }
    }

    private var background: Color {
        switch style {
        case .primary: Brand.primary
        case .secondary: Brand.tonal
        case .destructive: Brand.danger
        case .outline: Brand.surface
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
        .background(Brand.surface, in: RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                .strokeBorder(Brand.separator, lineWidth: 1)
        )
    }
}

/// SF Symbol, or one of AUTHENTIC's own SVG icons (`asset`), on a soft rounded square.
struct IconTile: View {
    enum Tone { case neutral, success, warning, danger }

    var systemImage: String = ""
    /// Name of a template icon in Assets.xcassets/Icons; used instead of `systemImage`.
    var asset: String?
    var tone: Tone = .neutral
    var size: CGFloat = Size.rowIcon

    @ViewBuilder private var glyph: some View {
        if let asset {
            BrandIcon(asset, size: size * 0.45)
        } else {
            Image(systemName: systemImage)
                .font(.system(size: size * 0.45, weight: .semibold))
        }
    }

    var body: some View {
        glyph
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

/// One of AUTHENTIC's own icons (SVG template images in Assets.xcassets/Icons), tinted by the
/// foreground style like text.
struct BrandIcon: View {
    let name: String
    var size: CGFloat

    init(_ name: String, size: CGFloat = 18) {
        self.name = name
        self.size = size
    }

    var body: some View {
        Image(name)
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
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

// MARK: - Grouped settings layout

/// Small uppercase grey title above a white card ("ACCESS & BIOMETRICS"), as in iOS Settings.
struct GroupedSection<Content: View>: View {
    let title: String?
    var footer: String?
    @ViewBuilder var content: () -> Content

    init(_ title: String? = nil, footer: String? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.footer = footer
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            if let title {
                Text(title.uppercased())
                    .font(Typo.caption)
                    .foregroundStyle(Brand.textSecondary)
                    .padding(.leading, Spacing.xxs)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(spacing: 0, content: content)
                .padding(.horizontal, Spacing.m)
                .cardStyle()
            if let footer {
                Text(footer)
                    .font(Typo.caption.weight(.regular))
                    .foregroundStyle(Brand.textSecondary)
                    .padding(.horizontal, Spacing.xxs)
            }
        }
    }
}

/// Line icon, title, optional coloured subtitle, trailing value and an optional chevron:
/// the row of every settings card in the design.
struct SettingsRow<Trailing: View>: View {
    let systemImage: String
    let title: String
    var subtitle: String?
    var subtitleColor: Color = Brand.textSecondary
    /// Status under the title, e.g. "✓ Verified".
    var caption: CheckCaption?
    var value: String?
    var showsChevron = false
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: systemImage)
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(Brand.textPrimary)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(Typo.callout)
                    .foregroundStyle(Brand.textPrimary)
                if let subtitle {
                    Text(subtitle)
                        .font(Typo.footnote)
                        .foregroundStyle(subtitleColor)
                }
                if let caption { caption }
            }
            Spacer(minLength: Spacing.xs)
            if let value {
                Text(value)
                    .font(Typo.callout)
                    .foregroundStyle(Brand.textSecondary)
            }
            trailing()
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Brand.textSecondary.opacity(0.7))
                    .accessibilityHidden(true)
            }
        }
        .frame(minHeight: 48)
        .padding(.vertical, Spacing.xxs)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

extension SettingsRow where Trailing == EmptyView {
    init(systemImage: String, title: String, subtitle: String? = nil, subtitleColor: Color = Brand.textSecondary,
         caption: CheckCaption? = nil, value: String? = nil, showsChevron: Bool = false) {
        self.init(systemImage: systemImage, title: title, subtitle: subtitle, subtitleColor: subtitleColor,
                  caption: caption, value: value, showsChevron: showsChevron) { EmptyView() }
    }
}

/// Hairline between rows inside a card, indented past the icon.
struct RowDivider: View {
    var inset: CGFloat = 36

    var body: some View {
        Rectangle()
            .fill(Brand.separator)
            .frame(height: 1)
            .padding(.leading, inset)
    }
}

/// Small tinted tag under a log entry ("Success", "Blocked").
struct StatusTag: View {
    enum Tone { case success, danger, neutral }

    let text: String
    var tone: Tone = .success

    var body: some View {
        Text(text)
            .font(Typo.caption)
            .foregroundStyle(tone == .success ? Brand.successText : tone == .danger ? Brand.danger : Brand.textSecondary)
            .padding(.horizontal, Spacing.xs)
            .padding(.vertical, 3)
            .background(tone == .success ? Brand.successSoft : tone == .danger ? Brand.dangerSoft : Brand.surfaceMuted,
                        in: RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}

/// Green check (or grey/red state) with a coloured caption: "✓ Verified".
struct CheckCaption: View {
    enum Status { case done, pending, failed, unavailable }

    let text: String
    var state: Status = .done

    var body: some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: icon)
        }
        .font(Typo.footnote)
        .foregroundStyle(color)
        .labelStyle(TightLabelStyle())
    }

    private var icon: String {
        switch state {
        case .done: "checkmark.circle.fill"
        case .pending: "clock"
        case .failed: "xmark.circle.fill"
        case .unavailable: "minus.circle"
        }
    }

    private var color: Color {
        switch state {
        case .done: Brand.successText
        case .pending, .unavailable: Brand.textSecondary
        case .failed: Brand.danger
        }
    }
}

struct TightLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.icon
            configuration.title
        }
    }
}

/// Circle with the first letter of the e-mail address. No photo is ever collected for it.
struct AvatarInitial: View {
    enum Style { case outline, filled }

    let email: String?
    var size: CGFloat = 36
    /// `.outline`: white circle, navy letter. `.filled`: navy circle, white letter (Home header).
    var style: Style = .outline

    var body: some View {
        Text(email?.first.map { String($0).uppercased() } ?? "?")
            .font(.system(size: size * 0.42, weight: .semibold, design: .rounded))
            .foregroundStyle(style == .filled ? Color.white : Brand.navy)
            .frame(width: size, height: size)
            .background(style == .filled ? Brand.navy : Color.white, in: Circle())
            .overlay(Circle().strokeBorder(style == .filled ? Color.clear : Brand.separator, lineWidth: 1))
            .accessibilityHidden(true)
    }
}

/// Corner brackets around a camera frame (QR and document scanners).
struct ScanFrameCorners: Shape {
    var length: CGFloat = 28
    var radius: CGFloat = 12

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let r = radius, l = length
        // top-left
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + l))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        path.addQuadCurve(to: CGPoint(x: rect.minX + r, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + l, y: rect.minY))
        // top-right
        path.move(to: CGPoint(x: rect.maxX - l, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + r), control: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + l))
        // bottom-right
        path.move(to: CGPoint(x: rect.maxX, y: rect.maxY - l))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - r, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - l, y: rect.maxY))
        // bottom-left
        path.move(to: CGPoint(x: rect.minX + l, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - r), control: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - l))
        return path
    }
}

/// Torch on/off for the back camera, used next to the scanners.
enum Torch {
    static var isAvailable: Bool { AVCaptureDevice.default(for: .video)?.hasTorch == true }

    /// Returns the new state; false when the torch could not be switched.
    @discardableResult
    static func set(_ on: Bool) -> Bool {
        guard let device = AVCaptureDevice.default(for: .video), device.hasTorch else { return false }
        do {
            try device.lockForConfiguration()
            device.torchMode = on ? .on : .off
            device.unlockForConfiguration()
            return on
        } catch {
            return false
        }
    }
}

/// Grey one-line placeholder card (errors, empty lists).
struct EmptyCardRow: View {
    let systemImage: String
    let text: String

    var body: some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: systemImage)
                .foregroundStyle(Brand.textSecondary)
            Text(text)
                .font(Typo.footnote)
                .foregroundStyle(Brand.textSecondary)
            Spacer(minLength: 0)
        }
        .padding(Spacing.m)
        .background(Brand.surfaceMuted, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }
}
