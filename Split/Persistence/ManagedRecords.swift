import CoreData

// Hand-written managed object classes (the model's codegen is "Manual/None"), so the
// types and optionality are visible in the source and in code review.
//
// Only the persistence layer touches these. Everything above it works with SplitKit's
// value types (`Bill`, `Person`, `LineItem`), which are `Sendable` and safe to pass
// between threads. Managed objects belong to one context's queue.

@objc(SplitRecord)
final class SplitRecord: NSManagedObject {
    @NSManaged var id: UUID
    @NSManaged var title: String
    @NSManaged var createdAt: Date
    /// Decimal attributes come back as `NSDecimalNumber`: exact, no binary rounding.
    @NSManaged var tax: NSDecimalNumber
    /// "percent" or "amount"; with `tipValue`, stores a `TipRule`.
    @NSManaged var tipKind: String
    @NSManaged var tipValue: NSDecimalNumber
    /// The bill's total, stored when saving so the history list doesn't have to load
    /// every item of every split to show it.
    @NSManaged var total: NSDecimalNumber
    @NSManaged var items: Set<ItemRecord>
    @NSManaged var people: Set<PersonRecord>

    @nonobjc static func fetchRequest() -> NSFetchRequest<SplitRecord> {
        NSFetchRequest(entityName: "SplitRecord")
    }
}

@objc(ItemRecord)
final class ItemRecord: NSManagedObject {
    @NSManaged var id: UUID
    @NSManaged var name: String
    @NSManaged var quantity: Int64
    @NSManaged var price: NSDecimalNumber
    /// Order on the receipt. To-many relationships are unordered sets; an explicit index is
    /// simpler and faster than an ordered relationship.
    @NSManaged var position: Int64
    @NSManaged var split: SplitRecord?
    @NSManaged var assignees: Set<PersonRecord>
}

@objc(PersonRecord)
final class PersonRecord: NSManagedObject {
    @NSManaged var id: UUID
    @NSManaged var name: String
    /// A `PersonColor` raw value. The token is stored, not a color, so palette changes
    /// don't need a migration.
    @NSManaged var colorName: String
    @NSManaged var position: Int64
    @NSManaged var split: SplitRecord?
    @NSManaged var items: Set<ItemRecord>
}
