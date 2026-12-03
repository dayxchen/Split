import Foundation

/// Splits an amount of money into whole-cent shares that add up to exactly the original.
///
/// Uses the largest-remainder (Hamilton) method:
/// 1. Work out each share exactly, in cents (e.g. 1000¢ / 3 = 333.33…¢).
/// 2. Round every share down to a whole cent (333¢ each, 999¢ in total).
/// 3. Give the leftover cents (here 1¢), one each, to the shares that lost the most in step 2.
///    Ties go to whoever comes first in `tieBreakOrder`.
///
/// No share ever moves more than one cent from its exact value, and the total is always
/// preserved. Rounding each share on its own can't promise that: 3 × $3.33 ≠ $10.00.
public enum CentAllocator {
    /// The exact (unrounded) shares of `total` in proportion to `weights`.
    ///
    /// If every weight is zero the amount is split evenly, so money never disappears.
    public static func exactShares(of total: Decimal, proportionalTo weights: [Decimal]) -> [Decimal] {
        guard !weights.isEmpty else { return [] }
        precondition(weights.allSatisfy { $0 >= 0 }, "Weights must not be negative")

        let weightSum = weights.sum()
        let effectiveWeights = weightSum > 0 ? weights : Array(repeating: 1, count: weights.count)
        let effectiveSum = weightSum > 0 ? weightSum : Decimal(weights.count)

        // Decimal division carries ~38 significant digits, so 1/3 ends in …3333 instead of
        // repeating forever. Rounding to 12 places removes that noise so an exact integer
        // (say 2 × 1/3 × 3/2) isn't mistaken for 0.999…
        return effectiveWeights.map { (total * $0 / effectiveSum).rounded(toPlaces: 12) }
    }

    /// Splits `total` (a whole number of cents) in proportion to `weights`.
    ///
    /// - Parameters:
    ///   - total: The amount to split. Must already be rounded to cents. May be negative
    ///     (a discount), in which case the extra cents are extra discount.
    ///   - weights: Non-negative weights, one per share. All zero means an even split.
    ///   - tieBreakOrder: A permutation of the share indices. When two shares lost exactly
    ///     the same amount to rounding, the leftover cent goes to whichever comes first here.
    ///     Defaults to index order.
    /// - Returns: One amount per weight, summing to exactly `total`.
    public static func allocate(
        _ total: Decimal,
        proportionalTo weights: [Decimal],
        tieBreakOrder: [Int]? = nil
    ) -> [Decimal] {
        guard !weights.isEmpty else { return [] }
        precondition(total.isWholeCents, "Round the total to cents before allocating it")
        let order = tieBreakOrder ?? Array(weights.indices)
        precondition(
            order.count == weights.count && Set(order) == Set(weights.indices),
            "tieBreakOrder must be a permutation of the weight indices"
        )

        if total < 0 {
            return allocate(-total, proportionalTo: weights, tieBreakOrder: order)
                .map { $0 == 0 ? 0 : -$0 }
        }

        let totalCents = total * 100
        let exactCents = exactShares(of: totalCents, proportionalTo: weights)
        var cents = exactCents.map { $0.rounded(toPlaces: 0, .down) }
        let leftover = NSDecimalNumber(decimal: totalCents - cents.sum()).intValue

        let rank = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
        let byLargestRemainder = weights.indices.sorted { a, b in
            let remainderA = exactCents[a] - cents[a]
            let remainderB = exactCents[b] - cents[b]
            if remainderA != remainderB { return remainderA > remainderB }
            return rank[a, default: a] < rank[b, default: b]
        }
        for index in byLargestRemainder.prefix(leftover) {
            cents[index] += 1
        }
        return cents.map { $0 / 100 }
    }

    /// Splits `total` evenly into `count` whole-cent shares.
    public static func allocateEvenly(_ total: Decimal, count: Int, tieBreakOrder: [Int]? = nil) -> [Decimal] {
        allocate(total, proportionalTo: Array(repeating: 1, count: count), tieBreakOrder: tieBreakOrder)
    }
}
