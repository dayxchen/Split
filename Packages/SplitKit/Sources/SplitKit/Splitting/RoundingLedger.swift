import Foundation

/// Tracks how far each person's charges have drifted from their exact share because of
/// rounding, and uses that to decide who gets the next leftover cent.
///
/// Without it, ties would always break the same way: split three $10 items three ways and
/// the first person pays the extra cent every time ($10.02 vs $9.99). With it, the extra
/// cent goes to whoever has been undercharged the most so far, so every person ends up
/// within a cent of their exact share across the whole bill.
struct RoundingLedger {
    /// Per person: the total charged so far minus their exact share. Positive means overcharged.
    private(set) var drift: [Decimal]

    init(count: Int) {
        drift = Array(repeating: 0, count: count)
    }

    /// Allocates `amount` across the people at the given positions (in proportion to
    /// `weights`) and records the rounding each one absorbed.
    mutating func allocate(_ amount: Decimal, among people: [Int], weights: [Decimal]) -> [Decimal] {
        guard !people.isEmpty else { return [] }

        // A leftover cent of a charge should go to the most undercharged person; a leftover
        // cent of a discount (a negative amount) to the most overcharged one.
        let isCharge = amount >= 0
        let tieBreakOrder = people.indices.sorted { a, b in
            let driftA = drift[people[a]]
            let driftB = drift[people[b]]
            if driftA != driftB { return isCharge ? driftA < driftB : driftA > driftB }
            return a < b
        }

        let shares = CentAllocator.allocate(amount, proportionalTo: weights, tieBreakOrder: tieBreakOrder)
        let exact = CentAllocator.exactShares(of: amount, proportionalTo: weights)
        for (offset, person) in people.enumerated() {
            drift[person] += shares[offset] - exact[offset]
        }
        return shares
    }
}
