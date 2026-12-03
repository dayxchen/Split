import Foundation
import SplitKit
@testable import Split

/// Builds an exact `Decimal` from a string (never from a `Double` literal).
func dec(_ text: String) -> Decimal {
    guard let value = Money.parse(text) else { preconditionFailure("Bad decimal literal: \(text)") }
    return value
}

extension MoneyFormatter {
    /// A fixed US formatter, so tests don't depend on the machine's region settings.
    static let unitedStates = MoneyFormatter(locale: Locale(identifier: "en_US"))
}
