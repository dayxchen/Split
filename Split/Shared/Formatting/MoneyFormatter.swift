import Foundation
import SplitKit

/// Formats and parses money for display and text fields, in the user's locale.
///
/// Injected rather than global, so tests can pin the locale: "$1,234.50" in the US and
/// "1.234,50 €" in Germany both come from here.
struct MoneyFormatter: Sendable {
    let locale: Locale
    let currencyCode: String

    init(locale: Locale = .autoupdatingCurrent, currencyCode: String? = nil) {
        self.locale = locale
        self.currencyCode = currencyCode ?? locale.currency?.identifier ?? "USD"
    }

    /// "$14.50"
    func string(from amount: Decimal) -> String {
        amount.formatted(.currency(code: currencyCode).locale(locale))
    }

    /// "14.50" (or "14,50"), without a currency symbol, to prefill a text field.
    func editingString(from amount: Decimal) -> String {
        amount.formatted(
            .number
                .precision(.fractionLength(2))
                .grouping(.never)
                .locale(locale)
        )
    }

    /// "18%"
    func percentString(_ percent: Decimal) -> String {
        (percent / 100).formatted(.percent.precision(.fractionLength(0...2)).locale(locale))
    }

    /// Reads what a user typed: "14.5", "$14.50", "1,234.50", "-5". Rounds to cents.
    ///
    /// Returns `nil` for empty or non-numeric input instead of guessing, so the form can
    /// keep its Save button disabled.
    func amount(from text: String) -> Decimal? {
        var numeric = text
        for symbol in Set([locale.currencySymbol, "$"].compactMap { $0 }) {
            numeric = numeric.replacingOccurrences(of: symbol, with: "")
        }
        numeric = numeric.trimmingCharacters(in: .whitespacesAndNewlines)

        // Only a sign, digits and separators are allowed. "12abc" is rejected instead of
        // being read as 12, which is what a lenient parser would do.
        guard numeric.wholeMatch(of: /[-+]?[\d.,'\s]*\d[\d.,'\s]*/) != nil,
              let value = try? Decimal(numeric, format: .number.locale(locale))
        else { return nil }
        return value.rounded()
    }

    /// Reads a typed percentage such as "18" or "17.5". Returns `nil` for negatives.
    func percent(from text: String) -> Decimal? {
        let cleaned = text.replacingOccurrences(of: "%", with: "")
        guard let value = amount(from: cleaned), value >= 0 else { return nil }
        return value
    }
}
