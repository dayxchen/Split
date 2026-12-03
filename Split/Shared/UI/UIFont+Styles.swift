import UIKit

extension UIFont {
    /// A text style's font with digits of equal width, so prices line up in a column.
    ///
    /// Built through `UIFontMetrics` rather than from `preferredFont(...).pointSize`: only a
    /// scaled font keeps following Dynamic Type when `adjustsFontForContentSizeCategory`
    /// is set.
    static func monospacedDigits(forTextStyle style: TextStyle, weight: Weight = .regular) -> UIFont {
        let base = UIFont.preferredFont(
            forTextStyle: style,
            compatibleWith: UITraitCollection(preferredContentSizeCategory: .large)
        )
        return UIFontMetrics(forTextStyle: style).scaledFont(
            for: .monospacedDigitSystemFont(ofSize: base.pointSize, weight: weight)
        )
    }

    /// The same font at a different weight, keeping its text style so it still scales.
    func withWeight(_ weight: Weight) -> UIFont {
        let descriptor = fontDescriptor.addingAttributes([
            .traits: [UIFontDescriptor.TraitKey.weight: weight],
        ])
        return UIFont(descriptor: descriptor, size: 0)
    }
}
