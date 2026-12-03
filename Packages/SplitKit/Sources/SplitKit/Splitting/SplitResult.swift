import Foundation

/// One person's part of one item.
public struct ItemPortion: Hashable, Sendable {
    public let item: LineItem
    /// How many people split the item (1 if it wasn't shared).
    public let sharedWith: Int
    /// This person's part of the item's price, in whole cents.
    public let amount: Decimal

    public var isShared: Bool { sharedWith > 1 }
}

/// What one person owes.
public struct PersonShare: Identifiable, Hashable, Sendable {
    public let person: Person
    public let portions: [ItemPortion]
    /// Their items, before tax and tip.
    public let subtotal: Decimal
    public let tax: Decimal
    public let tip: Decimal

    public var id: Person.ID { person.id }
    public var total: Decimal { subtotal + tax + tip }
}

/// The result of splitting a bill. `shares` always add up to exactly `total`.
public struct SplitResult: Hashable, Sendable {
    public let shares: [PersonShare]
    public let subtotal: Decimal
    public let tax: Decimal
    public let tip: Decimal

    public var total: Decimal { subtotal + tax + tip }
}

public enum SplitError: Error, Hashable, Sendable {
    case noPeople
    /// Some items have no one assigned. Carries their IDs so the UI can point at them.
    case unassignedItems([LineItem.ID])
}
