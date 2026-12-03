import Foundation
import SplitKit
import Testing
@testable import Split

/// Runs the real Core Data repository against a fresh store per test (SQLite at
/// /dev/null: in memory, but the same store type the app uses).
@Suite("CoreDataSplitRepository")
struct SplitRepositoryTests {
    let repository = CoreDataSplitRepository(stack: CoreDataStack(inMemory: true))

    private func date(_ iso: String) -> Date {
        ISO8601DateFormatter().date(from: iso)!
    }

    private func makeBill(title: String = "Dinner", createdAt: String = "2026-03-14T19:00:00Z", tip: TipRule = .percent(18)) -> Bill {
        let ana = Person(name: "Ana", color: .purple)
        let ben = Person(name: "Ben", color: .teal)
        let pizza = LineItem(name: "Pizza", price: dec("20.00"))
        let wine = LineItem(name: "Wine", quantity: 2, price: dec("18.40"))
        let coupon = LineItem(name: "Coupon", price: dec("-3.00"))
        return Bill(
            title: title,
            createdAt: date(createdAt),
            items: [pizza, wine, coupon],
            people: [ana, ben],
            assignments: [pizza.id: [ana.id, ben.id], wine.id: [ben.id], coupon.id: [ana.id]],
            tax: dec("3.33"),
            tip: tip
        )
    }

    @Test("A saved bill comes back identical: order, assignments, exact decimals and tip")
    func roundTrip() async throws {
        let bill = makeBill()
        try await repository.save(bill)

        let loaded = try #require(try await repository.bill(id: bill.id))
        #expect(loaded == bill)
    }

    @Test("A fixed-amount tip round-trips too")
    func amountTip() async throws {
        let bill = makeBill(tip: .amount(dec("7.25")))
        try await repository.save(bill)
        #expect(try await repository.bill(id: bill.id)?.tip == .amount(dec("7.25")))
    }

    @Test("Item order survives many items, though Core Data stores sets")
    func manyItemsKeepOrder() async throws {
        var bill = makeBill()
        bill.items = (1...30).map { LineItem(name: "Item \($0)", price: Decimal($0)) }
        bill.assignments = [:]
        try await repository.save(bill)

        let loaded = try #require(try await repository.bill(id: bill.id))
        #expect(loaded.items.map(\.name) == (1...30).map { "Item \($0)" })
    }

    @Test("Saving again replaces the split instead of adding a copy")
    func upsert() async throws {
        var bill = makeBill()
        try await repository.save(bill)

        bill.title = "Birthday"
        bill.removePerson(id: bill.people[1].id)
        bill.removeItem(id: bill.items[2].id)
        try await repository.save(bill)

        let summaries = try await repository.summaries()
        #expect(summaries.count == 1)
        #expect(summaries.first?.title == "Birthday")
        let loaded = try #require(try await repository.bill(id: bill.id))
        #expect(loaded == bill)
    }

    @Test("Summaries are newest first with stored totals and people")
    func summaries() async throws {
        let older = makeBill(title: "Lunch", createdAt: "2026-01-02T12:00:00Z")
        let newer = makeBill(title: "Dinner", createdAt: "2026-02-03T20:00:00Z")
        try await repository.save(older)
        try await repository.save(newer)

        let summaries = try await repository.summaries()
        #expect(summaries.map(\.title) == ["Dinner", "Lunch"])
        #expect(summaries[0].total == newer.total)
        #expect(summaries[0].people.map(\.name) == ["Ana", "Ben"])
        #expect(summaries[0].people.map(\.color) == [.purple, .teal])
    }

    @Test("Deleting removes the split and everything in it")
    func delete() async throws {
        let keep = makeBill(title: "Keep")
        let remove = makeBill(title: "Remove")
        try await repository.save(keep)
        try await repository.save(remove)

        try await repository.delete(id: remove.id)

        #expect(try await repository.summaries().map(\.title) == ["Keep"])
        #expect(try await repository.bill(id: remove.id) == nil)
        #expect(try await repository.bill(id: keep.id) == keep)
    }

    @Test("Deleting or loading an unknown ID is harmless")
    func unknownID() async throws {
        try await repository.delete(id: UUID())
        #expect(try await repository.bill(id: UUID()) == nil)
        #expect(try await repository.summaries().isEmpty)
    }
}
