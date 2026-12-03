import Foundation
import Testing
@testable import SplitKit

@Suite("CentAllocator")
struct CentAllocatorTests {
    @Test("Even splits always add back up to the total", arguments: [
        ("10.00", 3, ["3.34", "3.33", "3.33"]),
        ("0.01", 3, ["0.01", "0.00", "0.00"]),
        ("0.02", 3, ["0.01", "0.01", "0.00"]),
        ("100.00", 4, ["25.00", "25.00", "25.00", "25.00"]),
        ("1.00", 6, ["0.17", "0.17", "0.17", "0.17", "0.16", "0.16"]),
        ("0.00", 2, ["0.00", "0.00"]),
        ("7.77", 1, ["7.77"]),
    ])
    func evenSplit(total: String, count: Int, expected: [String]) {
        let shares = CentAllocator.allocateEvenly(dec(total), count: count)
        #expect(shares == expected.map(dec))
        #expect(shares.reduce(0, +) == dec(total))
    }

    @Test("Proportional split gives leftover cents to the largest remainders")
    func proportionalSplit() {
        // Exact shares: 1.00 × (1/6, 2/6, 3/6) = 0.1666…, 0.3333…, 0.50.
        // Floors are 0.16, 0.33, 0.50; the one leftover cent goes to the biggest remainder (0.1666…).
        let shares = CentAllocator.allocate(dec("1.00"), proportionalTo: [1, 2, 3])
        #expect(shares == [dec("0.17"), dec("0.33"), dec("0.50")])
    }

    @Test("Tie-break order decides who gets the cent when remainders are equal")
    func tieBreakOrder() {
        let shares = CentAllocator.allocateEvenly(dec("10.00"), count: 3, tieBreakOrder: [2, 0, 1])
        #expect(shares == [dec("3.33"), dec("3.33"), dec("3.34")])
    }

    @Test("All-zero weights fall back to an even split instead of losing money")
    func zeroWeights() {
        let shares = CentAllocator.allocate(dec("5.00"), proportionalTo: [0, 0])
        #expect(shares == [dec("2.50"), dec("2.50")])
    }

    @Test("Zero weight gets nothing when others have weight")
    func zeroWeightAmongOthers() {
        let shares = CentAllocator.allocate(dec("9.00"), proportionalTo: [0, 1, 2])
        #expect(shares == [dec("0.00"), dec("3.00"), dec("6.00")])
    }

    @Test("Negative totals (discounts) split symmetrically")
    func negativeTotal() {
        let shares = CentAllocator.allocateEvenly(dec("-10.00"), count: 3)
        #expect(shares == [dec("-3.34"), dec("-3.33"), dec("-3.33")])
        #expect(shares.reduce(0, +) == dec("-10.00"))
    }

    @Test("Repeating-decimal weights don't cause off-by-one floors")
    func repeatingDecimalWeights() {
        // 10/3 and 20/3 as Decimals are 3.333… and 6.666… with finite precision; the exact
        // split of $9.00 is $3.00 / $6.00 and must not come out as $2.99 / $6.01.
        let third = dec("10") / 3
        let twoThirds = dec("20") / 3
        let shares = CentAllocator.allocate(dec("9.00"), proportionalTo: [third, twoThirds])
        #expect(shares == [dec("3.00"), dec("6.00")])
    }

    @Test("Empty weights give an empty result")
    func emptyWeights() {
        #expect(CentAllocator.allocate(dec("1.00"), proportionalTo: []).isEmpty)
    }

    @Test("Randomized: shares always sum to the total and stay within a cent of exact", arguments: 0..<50)
    func randomizedInvariant(seed: UInt64) {
        var rng = SeededGenerator(seed: seed)
        let total = Decimal(Int.random(in: -10_000...100_000, using: &rng)) / 100
        let weights = (0..<Int.random(in: 1...8, using: &rng)).map { _ in
            Decimal(Int.random(in: 0...50_000, using: &rng)) / 100
        }

        let shares = CentAllocator.allocate(total, proportionalTo: weights)
        let exact = CentAllocator.exactShares(of: total, proportionalTo: weights)

        #expect(shares.reduce(0, +) == total)
        for (share, exactShare) in zip(shares, exact) {
            #expect(share.isWholeCents)
            #expect(abs(share - exactShare) < dec("0.01"))
        }
    }
}
