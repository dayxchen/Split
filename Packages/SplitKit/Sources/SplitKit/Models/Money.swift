import Foundation

/// Helpers for working with money as `Decimal`.
///
/// Money never passes through `Double`: binary floating point can't represent most
/// decimal fractions exactly (`0.1 + 0.2 != 0.3`), and those errors surface as
/// off-by-a-cent totals. Note that `Decimal(14.99)` is also unsafe — the literal is a
/// `Double` first — so string input goes through `Money.parse(_:)`.
public enum Money {
    private static let posixLocale = Locale(identifier: "en_US_POSIX")

    /// Parses a plain amount such as `"12.50"`, `"-4"` or `"1,234.50"`.
    ///
    /// Returns `nil` for anything that isn't entirely a number. (`Decimal(string:)` alone
    /// happily parses the prefix of `"12abc"`, which is not what we want.)
    public static func parse(_ text: String) -> Decimal? {
        let cleaned = text
            .trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: ",", with: "")
        guard cleaned.wholeMatch(of: /-?\d+(\.\d+)?/) != nil else { return nil }
        return Decimal(string: cleaned, locale: posixLocale)
    }
}

public extension Decimal {
    /// Rounds to `places` decimal places.
    ///
    /// The default `.plain` mode rounds half away from zero (2.345 → 2.35), which is what
    /// people expect on a receipt.
    func rounded(toPlaces places: Int = 2, _ mode: NSDecimalNumber.RoundingMode = .plain) -> Decimal {
        var source = self
        var result = Decimal()
        NSDecimalRound(&result, &source, places, mode)
        return result
    }

    /// `true` when the value has no fractional cents.
    var isWholeCents: Bool { self == rounded() }
}

extension Sequence where Element == Decimal {
    /// Sum of the elements; `0` when empty.
    func sum() -> Decimal { reduce(0, +) }
}
