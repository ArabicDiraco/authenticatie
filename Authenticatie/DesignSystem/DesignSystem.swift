import SwiftUI
import UIKit

// House style design tokens. Every screen takes its colours, type, spacing,
// radii, shadows and motion from here; see docs/DESIGN_SYSTEM.md.

// MARK: - Colour
//
// Matches the Diro banking app of Arabic Diraco (sampled from its screens): white screens with
// light-grey borderless cards, navy capsule buttons, Diro blue for accents and the active tab,
// a blue gradient header on Home, light-blue secondary buttons and highlight cards.
// One green is reserved for "secure / verified".

enum Brand {
    // Fixed reference values
    static let navy = Color(hex: 0x0E2A3F)
    /// Diro blue: active tab, links, highlight text, progress bars.
    static let diroBlue = Color(hex: 0x2B57A0)
    /// Brand accent (Deep Indigo). Used sparingly: links, selection, focus.
    static let deepIndigo = Color(hex: 0x271F70)
    static let green = Color(hex: 0x00C985)
    static let pureWhite = Color(hex: 0xFFFFFF)

    // Semantic roles (light / dark)

    /// Screen background of full-screen flows (sign-in, identity flow).
    static let background = Color(light: 0xFFFFFF, dark: 0x0B0D10)
    /// Page behind cards. White, as in Diro: the cards are grey, not the page.
    static let groupedBackground = Color(light: 0xFFFFFF, dark: 0x0B0D10)
    /// Input fields, logo tiles, outline buttons.
    static let surface = Color(light: 0xFFFFFF, dark: 0x16191D)
    /// Content cards and grouped lists: light grey, no border (Diro).
    static let card = Color(light: 0xF4F5F7, dark: 0x17191D)
    /// Highlight card ("All accounts together"): pale blue with Diro-blue text.
    static let highlight = Color(light: 0xEAF0F9, dark: 0x13233A)
    static let highlightText = Color(light: 0x2B57A0, dark: 0x8FB2EE)
    /// Secondary capsule buttons ("Withdraw"): light blue fill, navy label.
    static let tonal = Color(light: 0xCAE3FD, dark: 0x1D3554)
    static let onTonal = Color(light: 0x0E2A3F, dark: 0xDCE8FA)
    /// Home header gradient, top to bottom.
    static let heroGradient = [Color(light: 0x2D69B4, dark: 0x173C6E), Color(light: 0x5F92CC, dark: 0x13305A),
                               Color(light: 0xB4D3EF, dark: 0x0F1E33)]
    /// Secondary fills: search field, icon tiles, empty code boxes, grouped rows.
    static let surfaceMuted = Color(light: 0xEBEDF0, dark: 0x1F2328)
    static let separator = Color(light: 0xE9EBEF, dark: 0x2A2F35)
    static let textPrimary = Color(light: 0x171717, dark: 0xF4F5F7)
    static let textSecondary = Color(light: 0x858B95, dark: 0x8F96A0)
    /// Primary buttons. Navy on light; a light fill on dark so it keeps its contrast.
    static let primary = Color(light: 0x0E2A3F, dark: 0xE9EEF2)
    static let onPrimary = Color(light: 0xFFFFFF, dark: 0x0E2A3F)
    /// Links, focus rings, selection, the active tab: Diro blue.
    static let interactive = Color(light: 0x2B57A0, dark: 0x8FB2EE)
    /// Text and icons drawn on top of `interactive`.
    static let onInteractive = Color(light: 0xFFFFFF, dark: 0x0E2A3F)
    /// Verified / secure / approved. Only for states that are genuinely true.
    static let success = Color(light: 0x00C985, dark: 0x00C985)
    /// Text on a `success` fill (white on this green fails contrast).
    static let onSuccess = Color(light: 0x06281B, dark: 0x06281B)
    /// Green text and small icons on light backgrounds (the fill green is too light for text).
    static let successText = Color(light: 0x00794F, dark: 0x3BE0A6)
    /// Tinted background for success pills and icons.
    static let successSoft = Color(light: 0xE5F9F1, dark: 0x0F2A21)
    /// Only for genuine security warnings and destructive actions.
    static let danger = Color(light: 0xD92D4A, dark: 0xFF5C72)
    static let dangerSoft = Color(light: 0xFCEBEE, dark: 0x3A1820)
    static let warning = Color(light: 0xB86E00, dark: 0xF5A524)
    static let warningSoft = Color(light: 0xFFF4E0, dark: 0x33260F)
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
    /// Large screen titles ("Good morning", "Authenticator").
    static let largeTitle = Font.system(size: 30, weight: .bold)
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
    /// Buttons are capsules (Diro); kept for the few square-ish controls.
    static let button: CGFloat = 27
    static let card: CGFloat = 14
    static let sheet: CGFloat = 32
}

enum Size {
    static let buttonHeight: CGFloat = 52
    static let rowIcon: CGFloat = 36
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

    /// Barely there: cards rely on the hairline border, not on shadow.
    static let card = ShadowToken(color: Color.black.opacity(0.02), radius: 6, y: 1)
    static let raised = ShadowToken(color: Color.black.opacity(0.14), radius: 20, y: 10)
}

extension View {
    func shadow(_ token: ShadowToken) -> some View {
        shadow(color: token.color, radius: token.radius, y: token.y)
    }

    /// Standard content card, as in Diro: light-grey fill, no border, no shadow.
    func cardStyle(radius: CGFloat = Radius.card) -> some View {
        background(Brand.card, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }

    /// Pale-blue highlight card for the one thing that matters most on a screen.
    func highlightCardStyle(radius: CGFloat = Radius.card) -> some View {
        background(Brand.highlight, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

// MARK: - Navigation header

extension View {
    /// Large left-aligned title with the back link above it ("‹ Payments / Beneficiaries"), as in
    /// Diro. iOS 26 shows the subtitle under the title; earlier versions keep the compact centred title.
    @ViewBuilder
    func navigationHeader(_ title: String, subtitle: String? = nil) -> some View {
        if #available(iOS 26.0, *) {
            navigationTitle(title)
                .navigationSubtitle(subtitle ?? "")
                .navigationBarTitleDisplayMode(.large)
        } else {
            compactNavigationHeader(title, subtitle: subtitle)
        }
    }

    private func compactNavigationHeader(_ title: String, subtitle: String?) -> some View {
        navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 1) {
                        Text(title)
                            .font(Typo.headline)
                            .foregroundStyle(Brand.textPrimary)
                        if let subtitle {
                            Text(subtitle)
                                .font(Typo.caption.weight(.regular))
                                .foregroundStyle(Brand.textSecondary)
                        }
                    }
                    .multilineTextAlignment(.center)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                }
            }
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

// MARK: - iOS 26 Liquid Glass
//
// Glass is for the functional layer that floats above content (tab bar, toasts, overlays on the
// camera), never for content itself. Building with the iOS 26 SDK (Xcode 26) gives the tab bar,
// navigation bars, toolbars and sheets Liquid Glass automatically; these helpers cover our own
// floating controls and fall back to a material on iOS 17–18.

extension View {
    /// Liquid Glass on iOS 26, a regular material before.
    @ViewBuilder
    func floatingGlass<S: Shape>(in shape: S) -> some View {
        if #available(iOS 26.0, *) {
            glassEffect(.regular, in: shape)
        } else {
            background(.regularMaterial, in: shape)
        }
    }

    /// Screens without a navigation bar: the status-bar area is painted in the screen's own
    /// background, with a short fade below it, so content scrolling up slides away under the
    /// clock (as in native apps) and there is no visible band while the screen is at rest.
    func statusBarScrim() -> some View {
        overlay(alignment: .top) {
            VStack(spacing: 0) {
                Color.clear
                    .frame(height: 0)
                    .background(Brand.groupedBackground, ignoresSafeAreaEdges: .top)
                LinearGradient(colors: [Brand.groupedBackground, Brand.groupedBackground.opacity(0)],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: 12)
            }
            .allowsHitTesting(false)
        }
    }
}
