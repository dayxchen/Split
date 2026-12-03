import Foundation
import SplitKit

extension LineItem {
    /// The name as shown in lists, with the quantity when there's more than one:
    /// "2× Coffee". Every screen and the shared text use this, so they always match.
    var displayName: String {
        quantity > 1
            ? String(localized: "\(quantity)× \(name)", comment: "Quantity and item name, e.g. 2× Coffee")
            : name
    }
}
