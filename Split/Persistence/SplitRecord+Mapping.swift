import CoreData
import SplitKit

// Conversion between managed objects and SplitKit values. Kept in one file, so a change
// to the model is a change in one place.

extension SplitRecord {
    static func find(id: UUID, in context: NSManagedObjectContext) throws -> SplitRecord? {
        let request = fetchRequest()
        request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
        request.fetchLimit = 1
        return try context.fetch(request).first
    }

    /// Replaces this record's contents with `bill`.
    ///
    /// Items and people are deleted and inserted again rather than diffed. A split has a
    /// dozen rows at most, so rebuilding is cheap, and it can't leave a stale assignment
    /// behind.
    func update(from bill: Bill, in context: NSManagedObjectContext) {
        id = bill.id
        title = bill.title
        createdAt = bill.createdAt
        tax = NSDecimalNumber(decimal: bill.tax)
        switch bill.tip {
        case .percent(let percent):
            tipKind = "percent"
            tipValue = NSDecimalNumber(decimal: percent)
        case .amount(let amount):
            tipKind = "amount"
            tipValue = NSDecimalNumber(decimal: amount)
        }
        total = NSDecimalNumber(decimal: bill.total)

        for item in items { context.delete(item) }
        for person in people { context.delete(person) }

        var peopleByID: [Person.ID: PersonRecord] = [:]
        for (index, person) in bill.people.enumerated() {
            let record = PersonRecord(context: context)
            record.id = person.id
            record.name = person.name
            record.colorName = person.color.rawValue
            record.position = Int64(index)
            record.split = self
            peopleByID[person.id] = record
        }

        for (index, item) in bill.items.enumerated() {
            let record = ItemRecord(context: context)
            record.id = item.id
            record.name = item.name
            record.quantity = Int64(item.quantity)
            record.price = NSDecimalNumber(decimal: item.price)
            record.position = Int64(index)
            record.split = self
            record.assignees = Set(bill.assignees(of: item.id).compactMap { peopleByID[$0.id] })
        }
    }

    var orderedPeople: [Person] {
        people
            .sorted { $0.position < $1.position }
            .map { Person(id: $0.id, name: $0.name, color: PersonColor(rawValue: $0.colorName) ?? .blue) }
    }

    var tipRule: TipRule {
        tipKind == "percent" ? .percent(tipValue.decimalValue) : .amount(tipValue.decimalValue)
    }

    var bill: Bill {
        let sortedItems = items.sorted { $0.position < $1.position }
        var assignments: [LineItem.ID: Set<Person.ID>] = [:]
        for item in sortedItems where !item.assignees.isEmpty {
            assignments[item.id] = Set(item.assignees.map(\.id))
        }
        return Bill(
            id: id,
            title: title,
            createdAt: createdAt,
            items: sortedItems.map {
                LineItem(id: $0.id, name: $0.name, quantity: Int($0.quantity), price: $0.price.decimalValue)
            },
            people: orderedPeople,
            assignments: assignments,
            tax: tax.decimalValue,
            tip: tipRule
        )
    }

    var summary: SplitSummary {
        SplitSummary(id: id, title: title, createdAt: createdAt, total: total.decimalValue, people: orderedPeople)
    }
}
