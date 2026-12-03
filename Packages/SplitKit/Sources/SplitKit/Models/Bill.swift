import Foundation

/// A receipt being split: its items, the people, who had what, plus tax and tip.
///
/// A value type, so every edit produces a new value. View models can diff old against new,
/// and the calculator gets an immutable snapshot.
public struct Bill: Identifiable, Hashable, Sendable {
    public let id: UUID
    public var title: String
    public var createdAt: Date
    public var items: [LineItem]
    public var people: [Person]
    /// Which people share each item. Unassigned items have no entry, or an empty set.
    public var assignments: [LineItem.ID: Set<Person.ID>]
    public var tax: Decimal
    public var tip: TipRule

    public init(
        id: UUID = UUID(),
        title: String = "",
        createdAt: Date = Date(),
        items: [LineItem] = [],
        people: [Person] = [],
        assignments: [LineItem.ID: Set<Person.ID>] = [:],
        tax: Decimal = 0,
        tip: TipRule = .noTip
    ) {
        self.id = id
        self.title = title
        self.createdAt = createdAt
        self.items = items
        self.people = people
        self.assignments = assignments
        self.tax = tax
        self.tip = tip
    }

    // MARK: - Totals

    /// Sum of all line items, each rounded to cents.
    public var subtotal: Decimal { items.map { $0.price.rounded() }.sum() }

    public var tipAmount: Decimal { tip.amount(onSubtotal: subtotal) }

    /// What the table pays in total. Every split adds up to exactly this.
    public var total: Decimal { subtotal + tax.rounded() + tipAmount }

    // MARK: - Assignments

    /// The people sharing an item, in the bill's people order. Ignores IDs of people who
    /// have been removed.
    public func assignees(of itemID: LineItem.ID) -> [Person] {
        let ids = assignments[itemID] ?? []
        return people.filter { ids.contains($0.id) }
    }

    public func isAssigned(_ itemID: LineItem.ID) -> Bool {
        !assignees(of: itemID).isEmpty
    }

    public var unassignedItems: [LineItem] {
        items.filter { !isAssigned($0.id) }
    }

    public var isFullyAssigned: Bool { unassignedItems.isEmpty }

    /// Adds the person to the item if they're not on it, removes them if they are.
    public mutating func toggle(_ personID: Person.ID, on itemID: LineItem.ID) {
        var ids = assignments[itemID] ?? []
        if ids.contains(personID) {
            ids.remove(personID)
        } else {
            ids.insert(personID)
        }
        assignments[itemID] = ids.isEmpty ? nil : ids
    }

    public mutating func setAssignees(_ personIDs: Set<Person.ID>, for itemID: LineItem.ID) {
        assignments[itemID] = personIDs.isEmpty ? nil : personIDs
    }

    // MARK: - Editing

    public mutating func removeItem(id: LineItem.ID) {
        items.removeAll { $0.id == id }
        assignments[id] = nil
    }

    /// Removes a person and takes them off every item they were sharing.
    public mutating func removePerson(id: Person.ID) {
        people.removeAll { $0.id == id }
        for (itemID, ids) in assignments where ids.contains(id) {
            setAssignees(ids.subtracting([id]), for: itemID)
        }
    }
}
