import Foundation
import SplitKit
import Testing
@testable import Split

@MainActor
@Suite("PeopleViewModel")
struct PeopleViewModelTests {
    private func makeViewModel(people: [Person] = [], items: [LineItem] = []) -> (PeopleViewModel, BillDraft) {
        let draft = BillDraft(bill: Bill(title: "Dinner", items: items, people: people))
        return (PeopleViewModel(draft: draft), draft)
    }

    @Test("Adding trims the name and gives each person a different color")
    func addPeople() {
        let (viewModel, draft) = makeViewModel()

        #expect(viewModel.addPerson(named: "  Ana "))
        #expect(viewModel.addPerson(named: "Ben"))

        #expect(draft.bill.people.map(\.name) == ["Ana", "Ben"])
        #expect(draft.bill.people.map(\.color) == [.blue, .orange])
        #expect(viewModel.state.people.map(\.initials) == ["A", "B"])
        #expect(viewModel.state.continueSubtitle == "2 people")
    }

    @Test("Blank names are ignored without an error")
    func blankName() {
        let (viewModel, draft) = makeViewModel()
        #expect(!viewModel.addPerson(named: "   "))
        #expect(draft.bill.people.isEmpty)
        #expect(viewModel.state.entryError == nil)
    }

    @Test("Duplicate names are rejected, ignoring case and accents, until the user types again")
    func duplicateName() {
        let (viewModel, draft) = makeViewModel(people: [Person(name: "Zoë", color: .blue)])

        #expect(!viewModel.addPerson(named: "zoe"))
        #expect(draft.bill.people.count == 1)
        #expect(viewModel.state.entryError == "zoe is already in the split.")

        viewModel.entryTextChanged()
        #expect(viewModel.state.entryError == nil)
    }

    @Test("Can continue once there is at least one person")
    func continueNeedsPeople() {
        var continued = false
        let (viewModel, _) = makeViewModel()
        viewModel.onContinue = { continued = true }

        viewModel.continueTapped()
        #expect(!viewModel.state.canContinue)
        #expect(!continued)

        viewModel.addPerson(named: "Ana")
        viewModel.continueTapped()
        #expect(viewModel.state.canContinue)
        #expect(viewModel.state.continueSubtitle == "1 person")
        #expect(continued)
    }

    @Test("Removing a person takes them off their items, and rows show item counts")
    func removePerson() throws {
        let ana = Person(name: "Ana", color: .blue)
        let ben = Person(name: "Ben", color: .orange)
        let burger = LineItem(name: "Burger", price: dec("12.00"))
        let fries = LineItem(name: "Fries", price: dec("4.00"))
        let (viewModel, draft) = makeViewModel(people: [ana, ben], items: [burger, fries])
        draft.update { bill in
            bill.setAssignees([ana.id], for: burger.id)
            bill.setAssignees([ana.id, ben.id], for: fries.id)
        }

        #expect(viewModel.state.people.map(\.detail) == ["On 2 items", "On 1 item"])

        viewModel.removePerson(id: ana.id)
        #expect(draft.bill.people == [ben])
        #expect(draft.bill.assignees(of: burger.id).isEmpty)
        #expect(draft.bill.assignees(of: fries.id) == [ben])
    }

    @Test("The person editor renames and recolors, and rejects another person's name")
    func editPerson() throws {
        let ana = Person(name: "Ana", color: .blue)
        let ben = Person(name: "Ben", color: .orange)
        let (viewModel, draft) = makeViewModel(people: [ana, ben])
        let editor = try #require(viewModel.makePersonEditor(for: ana.id))

        #expect(editor.canSave)
        editor.name = "BEN"
        #expect(!editor.canSave)
        #expect(editor.nameError == "BEN is already in the split.")

        editor.name = ""
        #expect(!editor.canSave)
        #expect(editor.nameError == nil)

        editor.name = " Ana Lopez "
        editor.color = .purple
        #expect(editor.canSave)
        editor.save()

        #expect(draft.bill.people.first == Person(id: ana.id, name: "Ana Lopez", color: .purple))
        #expect(viewModel.state.people.first?.initials == "AL")
    }

    @Test("Keeping your own name in the editor is allowed")
    func editKeepsOwnName() throws {
        let ana = Person(name: "Ana", color: .blue)
        let (viewModel, _) = makeViewModel(people: [ana])
        let editor = try #require(viewModel.makePersonEditor(for: ana.id))
        editor.name = "ana"
        #expect(editor.canSave)
    }
}
