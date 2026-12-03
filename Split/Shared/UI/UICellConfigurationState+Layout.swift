import UIKit

extension UICellConfigurationState {
    /// True at the accessibility text sizes. List rows with an amount on the trailing edge
    /// move it under the title there, because side by side the title gets squeezed down to
    /// a word per line. This is what `UIListContentConfiguration.valueCell()` does on its
    /// own; rows built from a subtitle cell plus a label accessory need to do it themselves.
    var prefersStackedLayout: Bool {
        traitCollection.preferredContentSizeCategory.isAccessibilityCategory
    }
}
