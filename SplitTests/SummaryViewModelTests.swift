import Foundation
import SplitKit
import Testing
@testable import Split

/// One bill with hand-checked numbers, used by both suites:
/// Pizza $20 shared by Ana and Ben, Salad $10 (Ana), 2× Beer $12 (Ben).
/// Subtotals: Ana $20, Ben $22, of $42. Tax $4.20 splits 2.00 / 2.20. A 20% tip is $8.40,
/// which splits 4.00 / 4.40. Totals: Ana $26.00, Ben $28.60, together $54.60.
private struct DinnerFixture {
    let ana = Person(name: "Ana", color: .blue)
    let ben = Person(name: "Ben", color: .orange)
    let pizza = LineItem(name: "Pizza", price: dec("20.00"))
    let salad = LineItem(name: "Salad", price: dec("10.00"))
    let beer = LineItem(name: "Beer", quantity: 2, price: dec("12.00"))
    let date = ISO8601DateFormatter().date(from: "2026-03-14T12:00:00Z")!

    var bill: Bill {
        Bill(
            title: "Dinner",
            createdAt: date,
            items: [pizza, salad, beer],
            people: [ana, ben],
            assignments: [pizza.id: [ana.id, ben.id], salad.id: [ana.id], beer.id: [ben.id]],
            tax: dec("4.20"),
            tip: .percent(20)
        )
    }
}

@MainActor
@Suite("SummaryViewModel")
struct SummaryViewModelTests {
    private let fixture = DinnerFixture()

    private func makeViewModel(_ bill: Bill) -> (SummaryViewModel, BillDraft) {
        let draft = BillDraft(bill: bill)
        return (SummaryViewModel(draft: draft, calculator: SplitCalculator(), formatter: .unitedStates), draft)
    }

    @Test("Shows each person's total with tax and tip split by what they ordered")
    func totals() throws {
        let state = makeViewModel(fixture.bill).0.state

        #expect(state.errorMessage == nil)
        #expect(state.total == "$54.60")
        #expect(state.subtitle == "Dinner · split between 2 people")
        #expect(state.people.map(\.name) == ["Ana", "Ben"])
        #expect(state.people.map(\.total) == ["$26.00", "$28.60"])
        #expect(state.people.map(\.detail) == ["2 items · tax and tip $6.00", "2 items · tax and tip $6.60"])
        #expect(state.people[0].accessibilityLabel == "Ana owes $26.00. 2 items · tax and tip $6.00")
        #expect(state.footnote?.contains("$54.60") == true)
    }

    @Test("Each person's breakdown lists their items, then tax and tip")
    func breakdown() {
        let ben = makeViewModel(fixture.bill).0.state.people[1]

        #expect(ben.lines.map(\.title) == ["Pizza", "2× Beer", "Tax", "Tip"])
        #expect(ben.lines.map(\.amount) == ["$10.00", "$12.00", "$2.20", "$4.40"])
        #expect(ben.lines.map(\.detail) == ["Shared by 2 · $20.00 in all", nil, "Share of $4.20", "Share of $8.40"])
    }

    @Test("Line IDs stay unique when a shared item appears under several people")
    func uniqueLineIDs() {
        let ids = makeViewModel(fixture.bill).0.state.people.flatMap { $0.lines.map(\.id) }
        #expect(Set(ids).count == ids.count)
    }

    @Test("Without tax or tip there are no tax or tip lines and no footnote")
    func noTaxOrTip() {
        var bill = fixture.bill
        bill.tax = 0
        bill.tip = .noTip
        let state = makeViewModel(bill).0.state

        #expect(state.people.map(\.total) == ["$20.00", "$22.00"])
        #expect(state.people[0].lines.map(\.title) == ["Pizza", "Salad"])
        #expect(state.people[0].detail == "2 items")
        #expect(state.footnote == nil)
    }

    @Test("An unassigned item shows a friendly error instead of a split")
    func unassignedError() {
        var bill = fixture.bill
        bill.setAssignees([], for: fixture.salad.id)
        let state = makeViewModel(bill).0.state

        #expect(state.errorMessage != nil)
        #expect(state.people.isEmpty)
        #expect(state.shareText == nil)
    }

    @Test("Updates when the shared bill changes")
    func followsDraft() {
        let (viewModel, draft) = makeViewModel(fixture.bill)
        draft.update { $0.tip = .noTip }
        #expect(viewModel.state.total == "$46.20")
    }

    @Test("Done calls the coordinator")
    func done() {
        var finished = false
        let viewModel = makeViewModel(fixture.bill).0
        viewModel.onDone = { finished = true }
        viewModel.doneTapped()
        #expect(finished)
    }
}

@Suite("SummaryTextFormatter")
struct SummaryTextFormatterTests {
    private let fixture = DinnerFixture()
    private let formatter = SummaryTextFormatter(formatter: .unitedStates)

    @Test("Formats a readable plain-text summary")
    func fullText() throws {
        let result = try SplitCalculator().split(fixture.bill)
        let text = formatter.text(for: result, title: "Dinner", date: fixture.date)

        #expect(text == """
        Dinner · Mar 14, 2026
        Total: $54.60

        Ana: $26.00
        • Pizza (shared by 2): $10.00
        • Salad: $10.00
        • Tax: $2.00
        • Tip: $4.00

        Ben: $28.60
        • Pizza (shared by 2): $10.00
        • 2× Beer: $12.00
        • Tax: $2.20
        • Tip: $4.40
        """)
    }

    @Test("Leaves out tax and tip lines when the bill has none")
    func noTaxOrTip() throws {
        var bill = fixture.bill
        bill.tax = 0
        bill.tip = .noTip
        let text = formatter.text(for: try SplitCalculator().split(bill), title: "Lunch", date: fixture.date)

        #expect(!text.contains("Tax"))
        #expect(!text.contains("Tip"))
        #expect(text.contains("Ana: $20.00"))
    }

    @Test("Uneven cents still add up: $10 three ways is 3.34 + 3.33 + 3.33")
    func roundingAddsUp() throws {
        let people = ["A", "B", "C"].map { Person(name: $0, color: .blue) }
        let item = LineItem(name: "Nachos", price: dec("10.00"))
        let bill = Bill(items: [item], people: people, assignments: [item.id: Set(people.map(\.id))])
        let text = formatter.text(for: try SplitCalculator().split(bill), title: "Snacks", date: fixture.date)

        #expect(text.contains("Total: $10.00"))
        let amounts = ["A", "B", "C"].compactMap { name in
            text.split(separator: "\n").first { $0.hasPrefix("\(name): ") }.map { $0.dropFirst(3) }
        }
        #expect(amounts.sorted() == ["$3.33", "$3.33", "$3.34"])
    }
}
