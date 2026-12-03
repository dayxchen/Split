import Foundation

/// A receipt line split into its text and the amount printed at the end.
struct PriceMatch: Hashable {
    /// The text before the amount, trimmed. Empty for a line that is only a price.
    let label: String
    let amount: Decimal

    /// Vision often reads the price column separately from the names, which gives lines
    /// like `$16.00` with no text.
    var isPriceOnly: Bool { !label.contains(where: \.isLetter) }
}

enum PriceMatcher {
    /// Matches a price at the very end of a line: `14.50`, `$14.50`, `1,234.50`, and the
    /// negative forms `-4.00`, `4.00-`, `(5.00)`. Requires exactly two decimal places,
    /// which filters out quantities, table numbers, percentages and phone numbers.
    private nonisolated(unsafe) static let trailingAmount =
        /(?<open>\()?(?<minus>-)? ?\$? ?(?<minusAfterSign>-)?(?<number>(?:\d{1,3}(?:,\d{3})+|\d+)\.\d{2})(?<close>\))?(?<trailingMinus>-)?$/

    /// Returns `nil` when the line doesn't end in a price.
    static func match(_ line: String) -> PriceMatch? {
        guard let match = line.firstMatch(of: trailingAmount),
              let magnitude = Money.parse(String(match.output.number))
        else { return nil }

        let output = match.output
        let isParenthesized = output.open != nil && output.close != nil
        let isNegative = isParenthesized
            || output.minus != nil
            || output.minusAfterSign != nil
            || output.trailingMinus != nil

        let label = line[..<match.range.lowerBound]
            .trimmingCharacters(in: CharacterSet(charactersIn: " :=$-"))
        return PriceMatch(label: label, amount: isNegative ? -magnitude : magnitude)
    }
}
