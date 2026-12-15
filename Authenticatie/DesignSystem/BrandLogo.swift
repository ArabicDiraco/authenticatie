import SwiftUI
import UIKit

/// The AUTHENTIC text logo: the wordmark outlines (Inter, see `brand/`) drawn in the text colour,
/// followed by a green verified seal. The seal is the standard SF Symbol, not the official
/// double-checkmark brand symbol, which is never redrawn in code.
struct Wordmark: View {
    enum Variant {
        /// Near-black in light mode, near-white in dark mode.
        case adaptive
        /// Kept for older call sites; same as `adaptive` now that no screen is full-bleed brand colour.
        case onBrand
    }

    var variant: Variant = .adaptive
    /// Cap height in points; the width follows the logo's proportions.
    var height: CGFloat = 24
    var showsBadge = true

    var body: some View {
        HStack(spacing: height * 0.25) {
            Image("WordmarkIndigo")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(height: height)
                .foregroundStyle(Brand.textPrimary)
            if showsBadge {
                Image(systemName: "checkmark.seal.fill")
                    .resizable()
                    .scaledToFit()
                    .frame(height: height * 1.05)
                    .foregroundStyle(Brand.success)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("AUTHENTIC")
    }
}

/// Brand block: the official double-checkmark symbol (when its file is supplied) above the wordmark.
///
/// The symbol must not be redrawn in code. Until the official file is added to
/// `Assets.xcassets/BrandLogo.imageset`, only the wordmark is shown.
struct BrandLogo: View {
    var size: CGFloat = 96
    var showsWordmark = true
    var variant: Wordmark.Variant = .adaptive

    private static let hasSymbolAsset = UIImage(named: "BrandLogo") != nil

    var body: some View {
        VStack(spacing: Spacing.l) {
            if Self.hasSymbolAsset {
                Image("BrandLogo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: size, height: size)
                    .padding(size * 0.15) // clear space around the mark
                    .accessibilityHidden(true)
            }
            if showsWordmark {
                Wordmark(variant: variant, height: Self.hasSymbolAsset ? 24 : 32)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("AUTHENTIC")
    }
}

#Preview {
    VStack(spacing: 40) {
        BrandLogo()
        Wordmark()
    }
}
