import Foundation
import SplitKit
import Testing
@testable import Split

@MainActor
@Suite("AssignViewModel")
struct AssignViewModelTests {
    let ana = Person(name: "Ana", color: .blue)
    let ben = Person(name: "Ben", color: .orange)
    let chloe = Person(name: "Chloe", color: .green)
    let pizza = LineItem(name: "Pizza", price: dec("10.00"))
    let salad = LineItem(name: "Salad", price: dec("8.50"))
    let wine = LineItem(name: "Wine", quantity: 2, price: dec("18.00"))

    private func makeViewModel() -> (AssignViewModel, BillDraft) {
        let bill = Bill(
            title: "Dinner",
            items: [pizza, salad, wine],
            people: [ana, ben, chloe],
            tax: dec("3.00"),
            tip: .percent(20)
        )
        let draft = BillDraft(bill: bill)
        return (AssignViewModel(draft: draft, calculator: SplitCalculator(), formatter: .unitedStates), draft)
    }

    @Test("Starts with the first person selected and everything unassigned")
    func initialState() {
        let (viewModel, _) = makeViewModel()
        let state = viewModel.state

        #expect(state.selectedPerson?.id == ana.id)
        #expect(state.people.map(\.isSelected) == [true, false, false])
        #expect(state.people.map(\.amount) == ["$0.00", "$0.00", "$0.00"])
        #expect(state.items.map(\.name) == ["Pizza", "Salad", "2× Wine"])
        #expect(state.items.allSatisfy { $0.detail == "Not assigned" })
        #expect(state.unassignedCount == 3)
        #expect(state.itemsHeader == "Items · 3 unassigned items")
        #expect(state.continueSubtitle == "3 items left to assign")
        #expect(!state.canContinue)
    }

    @Test("Tapping an item toggles the selected person on it")
    func tapToggles() {
        let (viewModel, draft) = makeViewModel()

        viewModel.itemTapped(id: pizza.id)
        #expect(draft.bill.assignees(of: pizza.id) == [ana])
        #expect(viewModel.state.items[0].includesSelectedPerson)
        #expect(viewModel.state.items[0].detail == "Ana")

        viewModel.itemTapped(id: pizza.id)
        #expect(draft.bill.assignees(of: pizza.id).isEmpty)
        #expect(!viewModel.state.items[0].includesSelectedPerson)
    }

    @Test("Selecting another person paints items for them, building up shared items")
    func sharedBySelection() {
        let (viewModel, draft) = makeViewModel()
        viewModel.itemTapped(id: pizza.id)
        viewModel.selectPerson(id: ben.id)
        viewModel.itemTapped(id: pizza.id)

        #expect(draft.bill.assignees(of: pizza.id) == [ana, ben])
        #expect(viewModel.state.selectedPerson?.id == ben.id)
        #expect(viewModel.state.items[0].detail == "Ana and Ben")
        #expect(viewModel.state.items[0].accessibilityLabel == "Pizza, $10.00, shared by Ana and Ben")
        #expect(viewModel.state.items[0].accessibilityHint == "Double-tap to remove Ben.")
        #expect(viewModel.state.items[1].accessibilityHint == "Double-tap to add Ben.")
    }

    @Test("Shared with the whole table reads Everyone")
    func everyone() {
        let (viewModel, draft) = makeViewModel()
        viewModel.shareWithEveryone(itemID: wine.id)

        #expect(draft.bill.assignees(of: wine.id) == [ana, ben, chloe])
        #expect(viewModel.state.items[2].detail == "Everyone")
        #expect(viewModel.state.items[2].accessibilityLabel == "2× Wine, $18.00, shared by everyone")

        viewModel.clearAssignees(itemID: wine.id)
        #expect(viewModel.state.items[2].detail == "Not assigned")
    }

    @Test("Running amounts come from the calculator, so cents match the summary")
    func runningAmounts() throws {
        let (viewModel, draft) = makeViewModel()
        // $10.00 three ways is 3.34 + 3.33 + 3.33, not 3.33 each.
        viewModel.shareWithEveryone(itemID: pizza.id)

        let amounts = viewModel.state.people.map(\.amount)
        #expect(amounts.sorted() == ["$3.33", "$3.33", "$3.34"])

        viewModel.selectPerson(id: chloe.id)
        viewModel.itemTapped(id: salad.id)
        viewModel.shareUnassignedWithEveryone()

        let split = try SplitCalculator().split(draft.bill)
        let expected = split.shares.map { MoneyFormatter.unitedStates.string(from: $0.subtotal) }
        #expect(viewModel.state.people.map(\.amount) == expected)
    }

    @Test("Share Unassigned fills only the items nobody has claimed")
    func shareUnassigned() {
        let (viewModel, draft) = makeViewModel()
        viewModel.itemTapped(id: salad.id)   // Ana's

        viewModel.shareUnassignedWithEveryone()

        #expect(draft.bill.assignees(of: salad.id) == [ana])
        #expect(draft.bill.assignees(of: pizza.id) == [ana, ben, chloe])
        #expect(draft.bill.assignees(of: wine.id) == [ana, ben, chloe])
        #expect(viewModel.state.unassignedCount == 0)
        #expect(viewModel.state.itemsHeader == "Items")
        #expect(viewModel.state.continueSubtitle == "Every item is assigned")
    }

    @Test("Continue is blocked until every item is assigned")
    func continueGate() {
        var continued = false
        let (viewModel, _) = makeViewModel()
        viewModel.onContinue = { continued = true }

        viewModel.itemTapped(id: pizza.id)
        viewModel.itemTapped(id: salad.id)
        viewModel.continueTapped()
        #expect(!continued)
        #expect(viewModel.state.continueSubtitle == "1 item left to assign")

        viewModel.itemTapped(id: wine.id)
        viewModel.continueTapped()
        #expect(continued)
    }

    @Test("Clear All removes every assignment")
    func clearAll() {
        let (viewModel, draft) = makeViewModel()
        viewModel.shareUnassignedWithEveryone()
        viewModel.clearAllAssignments()
        #expect(draft.bill.assignments.isEmpty)
        #expect(viewModel.state.unassignedCount == 3)
    }

    @Test("Each toggle says what changed, for VoiceOver")
    func announcements() {
        let (viewModel, _) = makeViewModel()

        #expect(viewModel.itemTapped(id: wine.id) == "Ana added to 2× Wine")
        #expect(viewModel.itemTapped(id: wine.id) == "Ana removed from 2× Wine")
        #expect(viewModel.toggle(personID: ben.id, onItem: pizza.id) == "Ben added to Pizza")
    }

    @Test("Removing the selected person elsewhere selects the first remaining person")
    func selectedPersonRemoved() {
        let (viewModel, draft) = makeViewModel()
        viewModel.selectPerson(id: ben.id)
        draft.update { $0.removePerson(id: ben.id) }

        #expect(viewModel.state.selectedPerson?.id == ana.id)
        viewModel.itemTapped(id: pizza.id)
        #expect(draft.bill.assignees(of: pizza.id) == [ana])
    }
}
