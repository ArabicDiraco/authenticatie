import SwiftUI
import UIKit

/// The AUTHENTIC text logo: Inter Display ExtraBold outlines with an Electric Green "I".
/// Source files and the generator script are in `brand/`.
struct Wordmark: View {
    enum Variant {
        /// Indigo in light mode, white in dark mode. For normal content screens.
        case adaptive
        /// Always white. For Deep Indigo brand surfaces (splash, lock, verified).
        case onBrand
    }

    var variant: Variant = .adaptive
    /// Cap height in points; the width follows the logo's proportions.
    var height: CGFloat = 24

    @Environment(\.colorScheme) private var colorScheme

    private var assetName: String {
        switch variant {
        case .onBrand: "WordmarkWhite"
        case .adaptive: colorScheme == .dark ? "WordmarkWhite" : "WordmarkIndigo"
        }
    }

    var body: some View {
        Image(assetName)
            .resizable()
            .scaledToFit()
            .frame(height: height)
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
    var variant: Wordmark.Variant = .onBrand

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
            .padding(40)
            .background(Brand.deepIndigo)
        Wordmark()
    }
}
