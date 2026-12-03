import Foundation

/// Turns a raw item label into a display name and a quantity.
///
/// `2 x CARNITAS TACO` → ("Carnitas Taco", 2)
/// `3 @ 3.50 Horchata` → ("Horchata", 3)
/// `Beer x2`           → ("Beer", 2)
/// `+ Add Steak`       → ("Add Steak", 1)
enum ItemNameCleaner {
    private nonisolated(unsafe) static let unitPrice = /(?<quantity>\d{1,2})\s*[@xX×]\s*\$?\d+\.\d{2}/
    private nonisolated(unsafe) static let leadingQuantity = /^(?<quantity>\d{1,2})\s*[xX×@]?\s+(?=\D)/
    private nonisolated(unsafe) static let trailingQuantity = /\s+[xX×]\s*(?<quantity>\d{1,2})$/

    static func clean(_ label: String) -> (name: String, quantity: Int) {
        var text = label
        var quantity = 1

        // Try the most specific pattern first; "3 @ 3.50" must not leave "3.50" in the name.
        if let match = text.firstMatch(of: unitPrice) {
            quantity = Int(match.output.quantity) ?? 1
            text.removeSubrange(match.range)
        } else if let match = text.firstMatch(of: leadingQuantity) {
            quantity = Int(match.output.quantity) ?? 1
            text.removeSubrange(match.range)
        } else if let match = text.firstMatch(of: trailingQuantity) {
            quantity = Int(match.output.quantity) ?? 1
            text.removeSubrange(match.range)
        }

        return (displayName(text), (1...99).contains(quantity) ? quantity : 1)
    }

    /// Trims stray symbols and fixes ALL-CAPS text, which is how most receipt printers
    /// print. "BBQ WINGS" → "BBQ Wings": words without vowels are usually abbreviations,
    /// so they stay in capitals.
    static func displayName(_ text: String) -> String {
        let trimmed = text
            .replacing(/\s+/, with: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: " -+*•#.:$=,"))

        guard trimmed.contains(where: \.isLetter),
              !trimmed.contains(where: \.isLowercase)
        else { return trimmed }

        return trimmed
            .split(separator: " ")
            .map { word in
                let hasVowel = word.contains { "AEIOUY".contains($0) }
                guard hasVowel else { return String(word) }
                return word.prefix(1) + word.dropFirst().lowercased()
            }
            .joined(separator: " ")
    }
}
