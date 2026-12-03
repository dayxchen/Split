import Foundation

/// How the tip is specified.
public enum TipRule: Hashable, Sendable {
    /// A percentage of the pre-tax subtotal, e.g. `.percent(18)` for 18%.
    case percent(Decimal)
    /// A fixed amount, e.g. a tip printed on the receipt.
    case amount(Decimal)

    public static let noTip = TipRule.amount(0)

    /// The tip in whole cents for a given subtotal.
    ///
    /// Percentages apply to the pre-tax subtotal: that's the common US convention, and it
    /// keeps the tip from depending on the local tax rate.
    public func amount(onSubtotal subtotal: Decimal) -> Decimal {
        switch self {
        case .percent(let percent):
            (max(subtotal, 0) * percent / 100).rounded()
        case .amount(let amount):
            amount.rounded()
        }
    }
}
