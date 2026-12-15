import SwiftUI
import UIKit

/// The official double-checkmark logo, drawn from the `BrandLogo` image in the asset catalog.
///
/// The logo must not be redrawn in code. Until the official file is added to
/// `Assets.xcassets/BrandLogo.imageset`, only the wordmark is shown.
struct BrandLogo: View {
    var size: CGFloat = 96
    var showsWordmark = true
    /// Wordmark colour: white on Deep Indigo, indigo on light backgrounds.
    var wordmarkColor: Color = Brand.pureWhite

    private static let hasLogoAsset = UIImage(named: "BrandLogo") != nil

    var body: some View {
        VStack(spacing: Spacing.m) {
            if Self.hasLogoAsset {
                Image("BrandLogo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: size, height: size)
                    .padding(size * 0.15) // clear space around the mark
                    .accessibilityHidden(true)
            }
            if showsWordmark {
                Text("Authenticatié")
                    .font(.system(size: Self.hasLogoAsset ? 28 : 34, weight: .bold))
                    .tracking(0.5)
                    .foregroundStyle(wordmarkColor)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Authenticatié")
    }
}
