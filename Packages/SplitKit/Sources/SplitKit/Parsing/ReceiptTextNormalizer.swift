import Foundation

/// Cleans up one line of OCR text before it's classified.
///
/// OCR misreads follow predictable patterns, mostly in the price at the end of a line:
/// `12.5O` (letter O), `S8.75` ($ read as S), `11,00` (comma decimal), `3 .25` (a split
/// token), `WINGS......11.00` (dot leaders), `6.50 T` (a "taxable" flag). Fixing them here
/// keeps the price matcher simple.
enum ReceiptTextNormalizer {
    static func normalize(_ raw: String) -> String {
        var line = raw
            .replacing(/\.{2,}/, with: " ")     // dot leaders
            .replacing(/\s+/, with: " ")
            .trimmingCharacters(in: .whitespaces)

        var tokens = line.split(separator: " ").map(String.init)
        dropTrailingFlag(&tokens)
        if let last = tokens.last {
            tokens[tokens.count - 1] = fixOCRDigits(in: last)
        }
        line = tokens.joined(separator: " ")

        // "3 .25" or "3. 25" → "3.25"
        line = line.replacing(/(\d) ?\. ?(\d{2})$/) { "\($0.output.1).\($0.output.2)" }
        // "11,00" → "11.00". A comma followed by exactly two digits at the end of the line
        // is a decimal separator; "1,234.50" doesn't match.
        line = line.replacing(/(\d),(\d{2})$/) { "\($0.output.1).\($0.output.2)" }
        return line
    }

    /// Removes a one- or two-letter tax flag after a price: `KEY LIME PIE 6.50 T`.
    private static func dropTrailingFlag(_ tokens: inout [String]) {
        guard tokens.count >= 2,
              let flag = tokens.last,
              flag.wholeMatch(of: /[A-Z]{1,2}/) != nil,
              tokens[tokens.count - 2].contains(where: \.isNumber)
        else { return }
        tokens.removeLast()
    }

    /// Fixes letters that OCR commonly confuses with digits, but only in a token that is
    /// clearly meant to be an amount (it has digits and a decimal point, and nothing else
    /// except the look-alike letters).
    private static func fixOCRDigits(in token: String) -> String {
        guard token.contains(where: \.isNumber),
              token.contains(where: { $0 == "." || $0 == "," }),
              token.wholeMatch(of: /[\d$SOoIl.,()\-]+/) != nil
        else { return token }

        var fixed = token
        if fixed.hasPrefix("S") { fixed = "$" + fixed.dropFirst() }
        return String(fixed.map { character -> Character in
            switch character {
            case "O", "o": "0"
            case "I", "l": "1"
            default: character
            }
        })
    }
}
