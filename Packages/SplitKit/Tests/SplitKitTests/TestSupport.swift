import Foundation
@testable import SplitKit

/// Builds a `Decimal` from a string literal. Tests never write `Decimal(14.99)`: that
/// literal is a `Double` first and isn't exact.
func dec(_ text: String) -> Decimal {
    guard let value = Money.parse(text) else {
        preconditionFailure("Bad decimal literal in test: \(text)")
    }
    return value
}

extension Bill {
    /// Adds an item shared by `people` and returns its ID. Keeps the test setups short.
    @discardableResult
    mutating func addItem(_ name: String, _ price: String, sharedBy people: [Person]) -> LineItem.ID {
        let item = LineItem(name: name, price: dec(price))
        items.append(item)
        setAssignees(Set(people.map(\.id)), for: item.id)
        return item.id
    }
}

/// A small, seedable random number generator, so randomized tests are reproducible.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }

    mutating func next() -> UInt64 {
        // SplitMix64
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
