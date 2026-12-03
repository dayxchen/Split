import Foundation

/// A named color token for a person.
///
/// The model stores a semantic name, not a `UIColor`, so SplitKit stays UI-framework-free
/// and persisted values survive palette tweaks. The app maps each case to a color that
/// adapts to light and dark mode.
public enum PersonColor: String, CaseIterable, Hashable, Sendable {
    case blue, orange, green, purple, pink, teal, yellow, red

    /// The least-used color so far, preferring palette order on ties, so a new person is
    /// always as distinguishable as possible from the people already added.
    public static func next(avoiding used: some Sequence<PersonColor>) -> PersonColor {
        var counts = Dictionary(uniqueKeysWithValues: allCases.map { ($0, 0) })
        for color in used { counts[color, default: 0] += 1 }
        let fewest = counts.values.min() ?? 0
        return allCases.first { counts[$0] == fewest } ?? .blue
    }
}

/// Someone taking part in the split.
public struct Person: Identifiable, Hashable, Sendable {
    public let id: UUID
    public var name: String
    public var color: PersonColor

    public init(id: UUID = UUID(), name: String, color: PersonColor) {
        self.id = id
        self.name = name
        self.color = color
    }

    /// Up to two initials for an avatar badge ("Ana Lopez" → "AL", "ben" → "B").
    public var initials: String {
        name.split(separator: " ")
            .prefix(2)
            .compactMap(\.first)
            .map { $0.uppercased() }
            .joined()
    }
}
