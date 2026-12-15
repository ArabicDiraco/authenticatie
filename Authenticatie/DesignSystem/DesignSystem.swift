import SwiftUI
import UIKit

// House style design tokens. Every screen takes its colours, type, spacing,
// radii, shadows and motion from here; see docs/DESIGN_SYSTEM.md.

// MARK: - Colour

enum Brand {
    // Official palette (fixed values)
    static let deepIndigo = Color(hex: 0x271F70)
    static let electricGreen = Color(hex: 0x00F28A)
    static let pureWhite = Color(hex: 0xFFFFFF)
    static let darkIndigo = Color(hex: 0x17134D)
    static let softIndigo = Color(hex: 0x39318A)
    static let lightBackground = Color(hex: 0xF6F7FC)
    static let secondaryText = Color(hex: 0x8585A0)
    static let border = Color(hex: 0xE5E5F0)

    // Semantic roles (adapt to light / dark mode)

    /// Screen background.
    static let background = Color(light: 0xF6F7FC, dark: 0x0C0A2B)
    /// Cards and input fields.
    static let surface = Color(light: 0xFFFFFF, dark: 0x17134D)
    /// Control fills inside a surface (empty code boxes, round icon buttons).
    static let surfaceMuted = Color(light: 0xF6F7FC, dark: 0x221C5E)
    static let separator = Color(light: 0xE5E5F0, dark: 0x2E2774)
    static let textPrimary = Color(light: 0x17134D, dark: 0xFFFFFF)
    static let textSecondary = Color(light: 0x8585A0, dark: 0xA3A3C2)
    /// Links, focus rings and selection. Indigo on light surfaces, green on dark,
    /// so it always has enough contrast.
    static let interactive = Color(light: 0x271F70, dark: 0x00F28A)
    /// Text and icons drawn on top of `interactive`.
    static let onInteractive = Color(light: 0xFFFFFF, dark: 0x17134D)
    /// Verified / secure / approved.
    static let success = electricGreen
    /// Text and icons drawn on Electric Green. White on green fails contrast.
    static let onSuccess = darkIndigo
    /// Only for genuine security warnings and destructive actions.
    static let danger = Color(light: 0xD92D4A, dark: 0xFF5C72)
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }

    init(light: UInt32, dark: UInt32) {
        self.init(UIColor { traits in
            UIColor(Color(hex: traits.userInterfaceStyle == .dark ? dark : light))
        })
    }
}

// MARK: - Typography (SF Pro Display for titles, SF Pro Text for body; iOS picks the optical size)

enum Typo {
    static let display = Font.system(size: 34, weight: .bold)
    static let title = Font.system(size: 28, weight: .bold)
    static let title2 = Font.system(size: 22, weight: .semibold)
    static let headline = Font.system(size: 17, weight: .semibold)
    static let body = Font.system(size: 17, weight: .regular)
    static let callout = Font.system(size: 15, weight: .regular)
    static let footnote = Font.system(size: 13, weight: .regular)
    static let caption = Font.system(size: 12, weight: .medium)
    /// One-time codes in lists.
    static let code = Font.system(size: 36, weight: .semibold).monospacedDigit()
    /// One-time codes on detail screens.
    static let codeLarge = Font.system(size: 44, weight: .semibold).monospacedDigit()
    /// Digits inside the code-entry boxes.
    static let codeDigit = Font.system(size: 26, weight: .bold).monospacedDigit()
}

// MARK: - Layout

enum Spacing {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    static let s: CGFloat = 12
    static let m: CGFloat = 16
    static let l: CGFloat = 20
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
    static let xxxl: CGFloat = 48
    /// Horizontal margin of full-screen flows.
    static let screen: CGFloat = 24
}

enum Radius {
    static let checkbox: CGFloat = 6
    static let small: CGFloat = 10
    static let field: CGFloat = 14
    static let card: CGFloat = 24
    static let sheet: CGFloat = 32
}

enum Size {
    static let buttonHeight: CGFloat = 54
    static let fieldHeight: CGFloat = 56
    static let codeBoxHeight: CGFloat = 60
    static let iconButton: CGFloat = 48
    static let serviceIcon: CGFloat = 44
}

// MARK: - Elevation

struct ShadowToken {
    let color: Color
    let radius: CGFloat
    let y: CGFloat

    static let card = ShadowToken(color: Brand.darkIndigo.opacity(0.06), radius: 16, y: 6)
    static let raised = ShadowToken(color: Brand.darkIndigo.opacity(0.18), radius: 20, y: 10)
}

extension View {
    func shadow(_ token: ShadowToken) -> some View {
        shadow(color: token.color, radius: token.radius, y: token.y)
    }

    /// Standard content card: surface fill, hairline border, soft shadow.
    func cardStyle(radius: CGFloat = Radius.card) -> some View {
        background(Brand.surface, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Brand.separator, lineWidth: 1)
            )
            .shadow(.card)
    }
}

// MARK: - Motion

enum Motion {
    static let quick = Animation.easeOut(duration: 0.15)
    static let standard = Animation.easeInOut(duration: 0.25)
    static let screen = Animation.easeInOut(duration: 0.35)
    static let pop = Animation.spring(response: 0.28, dampingFraction: 0.62)
    static let entrance = Animation.spring(response: 0.5, dampingFraction: 0.7)
}
