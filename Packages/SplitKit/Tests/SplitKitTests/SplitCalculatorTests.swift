import Foundation
import Testing
@testable import SplitKit

@Suite("SplitCalculator")
struct SplitCalculatorTests {
    let calculator = SplitCalculator()
    let ana = Person(name: "Ana", color: .blue)
    let ben = Person(name: "Ben", color: .orange)
    let cam = Person(name: "Cam", color: .green)

    private func share(of person: Person, in result: SplitResult) -> PersonShare {
        result.shares.first { $0.person.id == person.id }!
    }

    // MARK: - Items

    @Test("One person pays for everything")
    func singlePerson() throws {
        var bill = Bill(people: [ana], tax: dec("2.00"), tip: .amount(dec("3.00")))
        bill.addItem("Pasta", "18.00", sharedBy: [ana])
        bill.addItem("Wine", "12.00", sharedBy: [ana])

        let result = try calculator.split(bill)

        #expect(result.shares.count == 1)
        #expect(share(of: ana, in: result).total == dec("35.00"))
        #expect(result.total == dec("35.00"))
    }

    @Test("Unshared items go entirely to their owner")
    func separateItems() throws {
        var bill = Bill(people: [ana, ben])
        bill.addItem("Burger", "14.50", sharedBy: [ana])
        bill.addItem("Salad", "11.25", sharedBy: [ben])

        let result = try calculator.split(bill)

        #expect(share(of: ana, in: result).subtotal == dec("14.50"))
        #expect(share(of: ben, in: result).subtotal == dec("11.25"))
    }

    @Test("A shared item is split evenly and the leftover cent is kept")
    func sharedItemWithLeftoverCent() throws {
        var bill = Bill(people: [ana, ben, cam])
        bill.addItem("Nachos", "10.00", sharedBy: [ana, ben, cam])

        let result = try calculator.split(bill)
        let amounts = result.shares.map(\.subtotal)

        #expect(amounts.sorted() == [dec("3.33"), dec("3.33"), dec("3.34")])
        #expect(amounts.reduce(0, +) == dec("10.00"))
        #expect(result.shares.allSatisfy { $0.portions.first?.sharedWith == 3 })
    }

    @Test("Leftover cents rotate, so the same person doesn't absorb every extra cent")
    func leftoverCentsRotate() throws {
        var bill = Bill(people: [ana, ben, cam])
        for name in ["Nachos", "Wings", "Fries"] {
            bill.addItem(name, "10.00", sharedBy: [ana, ben, cam])
        }

        let result = try calculator.split(bill)

        // Each item gives one person $3.34; across three items each person gets one, so
        // everyone ends up at exactly their fair $10.00.
        #expect(result.shares.map(\.subtotal) == [dec("10.00"), dec("10.00"), dec("10.00")])
    }

    @Test("One cent shared by three goes to exactly one person")
    func oneCentAcrossThree() throws {
        var bill = Bill(people: [ana, ben, cam])
        bill.addItem("Mint", "0.01", sharedBy: [ana, ben, cam])

        let result = try calculator.split(bill)

        #expect(result.shares.map(\.total).sorted() == [dec("0.00"), dec("0.00"), dec("0.01")])
    }

    @Test("Mix of shared and individual items")
    func sharedAndIndividual() throws {
        var bill = Bill(people: [ana, ben])
        bill.addItem("Pizza", "24.00", sharedBy: [ana, ben])
        bill.addItem("Beer", "7.00", sharedBy: [ana])
        bill.addItem("Soda", "3.00", sharedBy: [ben])

        let result = try calculator.split(bill)

        #expect(share(of: ana, in: result).subtotal == dec("19.00"))
        #expect(share(of: ben, in: result).subtotal == dec("15.00"))
        #expect(share(of: ana, in: result).portions.map(\.amount) == [dec("12.00"), dec("7.00")])
    }

    @Test("Discounts reduce the shares of the people they're assigned to")
    func sharedDiscount() throws {
        var bill = Bill(people: [ana, ben])
        bill.addItem("Burger", "15.00", sharedBy: [ana])
        bill.addItem("Steak", "25.00", sharedBy: [ben])
        bill.addItem("Coupon", "-5.00", sharedBy: [ana, ben])

        let result = try calculator.split(bill)

        #expect(share(of: ana, in: result).subtotal == dec("12.50"))
        #expect(share(of: ben, in: result).subtotal == dec("22.50"))
        #expect(result.subtotal == dec("35.00"))
    }

    // MARK: - Tax and tip

    @Test("Tax is split in proportion to subtotals, not evenly")
    func proportionalTax() throws {
        var bill = Bill(people: [ana, ben], tax: dec("4.00"))
        bill.addItem("Steak", "30.00", sharedBy: [ana])
        bill.addItem("Soup", "10.00", sharedBy: [ben])

        let result = try calculator.split(bill)

        #expect(share(of: ana, in: result).tax == dec("3.00"))
        #expect(share(of: ben, in: result).tax == dec("1.00"))
    }

    @Test("Percentage tip is taken on the pre-tax subtotal and split proportionally")
    func percentTip() throws {
        var bill = Bill(people: [ana, ben], tax: dec("3.60"), tip: .percent(20))
        bill.addItem("Steak", "30.00", sharedBy: [ana])
        bill.addItem("Soup", "10.00", sharedBy: [ben])

        let result = try calculator.split(bill)

        #expect(result.tip == dec("8.00"))
        #expect(share(of: ana, in: result).tip == dec("6.00"))
        #expect(share(of: ben, in: result).tip == dec("2.00"))
        #expect(share(of: ana, in: result).total == dec("38.70"))
        #expect(share(of: ben, in: result).total == dec("12.90"))
    }

    @Test("Fixed tip amount is used as entered")
    func fixedTip() throws {
        var bill = Bill(people: [ana, ben], tip: .amount(dec("10.00")))
        bill.addItem("Steak", "30.00", sharedBy: [ana])
        bill.addItem("Soup", "10.00", sharedBy: [ben])

        let result = try calculator.split(bill)

        #expect(result.tip == dec("10.00"))
        #expect(share(of: ana, in: result).tip == dec("7.50"))
        #expect(share(of: ben, in: result).tip == dec("2.50"))
    }

    @Test("Percentage tip rounds to whole cents", arguments: [
        ("18", "33.33", "6.00"),    // 5.9994 → 6.00
        ("15", "10.10", "1.52"),    // 1.515 → 1.52 (half rounds up)
        ("17.5", "40.00", "7.00"),
        ("0", "50.00", "0.00"),
    ])
    func percentTipRounding(percent: String, subtotal: String, expected: String) {
        #expect(TipRule.percent(dec(percent)).amount(onSubtotal: dec(subtotal)) == dec(expected))
    }

    @Test("Leftover tax and tip cents go to different people")
    func taxAndTipLeftoversSpreadOut() throws {
        var bill = Bill(people: [ana, ben, cam], tax: dec("1.00"), tip: .amount(dec("1.00")))
        bill.addItem("A", "10.00", sharedBy: [ana])
        bill.addItem("B", "10.00", sharedBy: [ben])
        bill.addItem("C", "10.00", sharedBy: [cam])

        let result = try calculator.split(bill)

        // Equal subtotals: tax and tip each leave one leftover cent. The ledger hands the
        // second one to someone who didn't get the first.
        let taxCent = result.shares.first { $0.tax == dec("0.34") }?.person
        let tipCent = result.shares.first { $0.tip == dec("0.34") }?.person
        #expect(taxCent != nil && tipCent != nil)
        #expect(taxCent != tipCent)
        #expect(result.shares.map(\.total).reduce(0, +) == dec("32.00"))
    }

    @Test("A person with no items owes nothing, not a share of tax and tip")
    func personWithNoItems() throws {
        var bill = Bill(people: [ana, ben], tax: dec("2.00"), tip: .percent(20))
        bill.addItem("Pasta", "20.00", sharedBy: [ana])

        let result = try calculator.split(bill)

        #expect(share(of: ben, in: result).total == 0)
        #expect(share(of: ana, in: result).total == dec("26.00"))
    }

    @Test("If every subtotal is zero, tax is split evenly so it isn't lost")
    func zeroSubtotalsFallBackToEvenSplit() throws {
        var bill = Bill(people: [ana, ben], tax: dec("1.01"))
        bill.addItem("Water", "0.00", sharedBy: [ana])
        bill.addItem("Bread", "0.00", sharedBy: [ben])

        let result = try calculator.split(bill)

        #expect(result.shares.map(\.tax).sorted() == [dec("0.50"), dec("0.51")])
    }

    @Test("Negative subtotals don't receive negative tax")
    func negativeSubtotalGetsNoTax() throws {
        var bill = Bill(people: [ana, ben], tax: dec("2.00"))
        bill.addItem("Steak", "20.00", sharedBy: [ana])
        bill.addItem("Gift card", "-5.00", sharedBy: [ben])

        let result = try calculator.split(bill)

        #expect(share(of: ben, in: result).tax == 0)
        #expect(share(of: ana, in: result).tax == dec("2.00"))
    }

    @Test("Prices with fractional cents are rounded before splitting")
    func fractionalCentPrices() throws {
        var bill = Bill(people: [ana])
        bill.addItem("Odd", "3.335", sharedBy: [ana])

        let result = try calculator.split(bill)

        #expect(result.total == dec("3.34"))
        #expect(share(of: ana, in: result).total == dec("3.34"))
    }

    // MARK: - Errors

    @Test("Splitting with no people is an error")
    func noPeople() {
        var bill = Bill()
        bill.items = [LineItem(name: "Tea", price: dec("3.00"))]
        #expect(throws: SplitError.noPeople) { try calculator.split(bill) }
    }

    @Test("Unassigned items are reported by ID")
    func unassignedItems() {
        var bill = Bill(people: [ana])
        bill.addItem("Burger", "14.00", sharedBy: [ana])
        let orphan = bill.addItem("Fries", "4.00", sharedBy: [])

        #expect(throws: SplitError.unassignedItems([orphan])) { try calculator.split(bill) }
    }

    @Test("Assignments to removed people don't count")
    func removedPersonLeavesItemUnassigned() {
        var bill = Bill(people: [ana, ben])
        let fries = bill.addItem("Fries", "4.00", sharedBy: [ben])
        bill.removePerson(id: ben.id)

        #expect(throws: SplitError.unassignedItems([fries])) { try calculator.split(bill) }
    }

    // MARK: - Invariants

    @Test("Randomized bills: shares sum exactly to the bill total", arguments: 0..<100)
    func randomizedBillsAddUp(seed: UInt64) throws {
        var rng = SeededGenerator(seed: seed)
        let people = (0..<Int.random(in: 1...6, using: &rng)).map {
            Person(name: "P\($0)", color: PersonColor.allCases[$0 % PersonColor.allCases.count])
        }
        var bill = Bill(
            people: people,
            tax: Decimal(Int.random(in: 0...2_000, using: &rng)) / 100,
            tip: Bool.random(using: &rng)
                ? .percent(Decimal(Int.random(in: 0...30, using: &rng)))
                : .amount(Decimal(Int.random(in: 0...3_000, using: &rng)) / 100)
        )
        for index in 0..<Int.random(in: 1...12, using: &rng) {
            let sharers = people.filter { _ in Bool.random(using: &rng) }
            let price = Decimal(Int.random(in: 1...5_000, using: &rng)) / 100
            bill.addItem("Item \(index)", "\(price)", sharedBy: sharers.isEmpty ? [people[0]] : sharers)
        }

        let result = try calculator.split(bill)

        #expect(result.shares.map(\.total).reduce(0, +) == bill.total)
        #expect(result.shares.map(\.subtotal).reduce(0, +) == bill.subtotal)
        #expect(result.shares.map(\.tax).reduce(0, +) == bill.tax)
        #expect(result.shares.map(\.tip).reduce(0, +) == bill.tipAmount)
        for share in result.shares {
            #expect(share.portions.map(\.amount).reduce(0, +) == share.subtotal)
            #expect(share.total.isWholeCents)
        }
    }
}
