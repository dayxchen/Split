import Foundation

/// Works out what each person owes for a `Bill`.
///
/// The rules:
/// - **Items**: a shared item's price is split evenly among the people sharing it.
/// - **Tax and tip**: split in proportion to each person's item subtotal, so the person who
///   ordered the steak pays more of the tip than the person who had soup.
/// - **Rounding**: every amount is in whole cents, and the shares always add up to the
///   bill's total. Leftover cents go out fairly (see `CentAllocator` and `RoundingLedger`),
///   so nobody keeps paying the extra cent.
///
/// A pure function of its input, with no state or side effects, which makes it simple to test.
public struct SplitCalculator: Sendable {
    public init() {}

    public func split(_ bill: Bill) throws(SplitError) -> SplitResult {
        guard !bill.people.isEmpty else { throw .noPeople }
        let unassigned = bill.unassignedItems
        guard unassigned.isEmpty else { throw .unassignedItems(unassigned.map(\.id)) }

        let people = bill.people
        let positionByID = Dictionary(
            people.enumerated().map { ($1.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        var ledger = RoundingLedger(count: people.count)
        var portions = Array(repeating: [ItemPortion](), count: people.count)

        // 1. Items: even split among the people sharing each one.
        for item in bill.items {
            let sharers = bill.assignees(of: item.id).compactMap { positionByID[$0.id] }
            let amounts = ledger.allocate(
                item.price.rounded(),
                among: sharers,
                weights: Array(repeating: 1, count: sharers.count)
            )
            for (person, amount) in zip(sharers, amounts) {
                portions[person].append(ItemPortion(item: item, sharedWith: sharers.count, amount: amount))
            }
        }
        let subtotals = portions.map { $0.map(\.amount).sum() }

        // 2. Tax and tip: proportional to subtotals. Someone whose discounts outweigh their
        //    items has a negative subtotal; they are weighted as zero rather than "owed" tax.
        let everyone = Array(people.indices)
        let weights = subtotals.map { max($0, 0) }
        let tax = bill.tax.rounded()
        let tip = bill.tipAmount
        let taxShares = ledger.allocate(tax, among: everyone, weights: weights)
        let tipShares = ledger.allocate(tip, among: everyone, weights: weights)

        let shares = people.indices.map { index in
            PersonShare(
                person: people[index],
                portions: portions[index],
                subtotal: subtotals[index],
                tax: taxShares[index],
                tip: tipShares[index]
            )
        }
        return SplitResult(shares: shares, subtotal: bill.subtotal, tax: tax, tip: tip)
    }
}
