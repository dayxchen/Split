import Foundation
import Testing
@testable import SplitKit

@Suite("Bill")
struct BillTests {
    let ana = Person(name: "Ana Lopez", color: .blue)
    let ben = Person(name: "ben", color: .orange)

    @Test("Toggling adds and removes a person from an item")
    func toggle() {
        var bill = Bill(people: [ana, ben])
        let item = bill.addItem("Pizza", "20.00", sharedBy: [])

        bill.toggle(ana.id, on: item)
        bill.toggle(ben.id, on: item)
        #expect(bill.assignees(of: item) == [ana, ben])

        bill.toggle(ana.id, on: item)
        #expect(bill.assignees(of: item) == [ben])

        bill.toggle(ben.id, on: item)
        #expect(bill.assignments[item] == nil)
        #expect(bill.unassignedItems.map(\.id) == [item])
    }

    @Test("Removing an item removes its assignments")
    func removeItem() {
        var bill = Bill(people: [ana])
        let item = bill.addItem("Pizza", "20.00", sharedBy: [ana])

        bill.removeItem(id: item)

        #expect(bill.items.isEmpty)
        #expect(bill.assignments.isEmpty)
    }

    @Test("Removing a person takes them off every item")
    func removePerson() {
        var bill = Bill(people: [ana, ben])
        let shared = bill.addItem("Pizza", "20.00", sharedBy: [ana, ben])
        let solo = bill.addItem("Beer", "6.00", sharedBy: [ben])

        bill.removePerson(id: ben.id)

        #expect(bill.assignments[shared] == [ana.id])
        #expect(bill.assignments[solo] == nil)
        #expect(bill.unassignedItems.map(\.id) == [solo])
    }

    @Test("Totals include rounded tax and tip")
    func totals() {
        var bill = Bill(people: [ana], tax: dec("1.234"), tip: .percent(10))
        bill.addItem("Pizza", "20.00", sharedBy: [ana])
        bill.addItem("Beer", "5.00", sharedBy: [ana])

        #expect(bill.subtotal == dec("25.00"))
        #expect(bill.tipAmount == dec("2.50"))
        #expect(bill.total == dec("28.73"))
    }

    @Test("Initials use the first letters of up to two words")
    func initials() {
        #expect(ana.initials == "AL")
        #expect(ben.initials == "B")
        #expect(Person(name: "Mary Jane Watson", color: .red).initials == "MJ")
    }

    @Test("New people get the least-used color")
    func nextColor() {
        #expect(PersonColor.next(avoiding: []) == .blue)
        #expect(PersonColor.next(avoiding: [.blue, .orange]) == .green)
        #expect(PersonColor.next(avoiding: PersonColor.allCases + [.blue]) == .orange)
    }

    @Test("Money.parse accepts plain amounts and rejects junk", arguments: [
        ("12.50", "12.50"), ("-4", "-4"), ("1,234.50", "1234.50"), (" 7.00 ", "7.00"),
    ])
    func moneyParseValid(text: String, expected: String) {
        #expect(Money.parse(text) == Decimal(string: expected, locale: Locale(identifier: "en_US_POSIX")))
    }

    @Test("Money.parse rejects non-numbers", arguments: ["12abc", "", "$5", "1.2.3", "abc"])
    func moneyParseInvalid(text: String) {
        #expect(Money.parse(text) == nil)
    }
}
