import Combine
import Foundation
import SplitKit

/// Drives the People screen: adding, editing and removing the people splitting the bill.
@MainActor
final class PeopleViewModel {
    struct PersonRow: Hashable, Identifiable {
        let id: Person.ID
        let name: String
        let initials: String
        let color: PersonColor
        /// "On 2 items", once items have been assigned to them.
        let detail: String?
    }

    struct State: Equatable {
        var people: [PersonRow]
        /// Shown under the name field when the last name couldn't be added.
        var entryError: String?
        var continueSubtitle: String?
        var canContinue: Bool
    }

    @Published private(set) var state: State
    /// Called when the user moves on to assigning items. Set by the coordinator.
    var onContinue: (() -> Void)?

    private let draft: BillDraft
    private var entryError: String?
    private var cancellables = Set<AnyCancellable>()

    init(draft: BillDraft) {
        self.draft = draft
        self.state = Self.makeState(for: draft.bill, entryError: nil)

        draft.$bill
            .dropFirst()
            .sink { [weak self] bill in
                guard let self else { return }
                state = Self.makeState(for: bill, entryError: entryError)
            }
            .store(in: &cancellables)
    }

    // MARK: - Actions

    /// Adds a person with the next unused color.
    /// - Returns: `true` if they were added, so the screen can clear the name field.
    @discardableResult
    func addPerson(named rawName: String) -> Bool {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return false }

        if let error = PersonNameRules.error(for: name, among: draft.bill.people, excluding: nil) {
            setEntryError(error)
            return false
        }
        setEntryError(nil)
        draft.update { bill in
            let color = PersonColor.next(avoiding: bill.people.map(\.color))
            bill.people.append(Person(name: name, color: color))
        }
        return true
    }

    /// Clears the error once the user starts typing again.
    func entryTextChanged() {
        setEntryError(nil)
    }

    func removePerson(id: Person.ID) {
        draft.update { $0.removePerson(id: id) }
    }

    func continueTapped() {
        guard state.canContinue else { return }
        onContinue?()
    }

    func makePersonEditor(for id: Person.ID) -> PersonEditorViewModel? {
        guard let person = draft.bill.people.first(where: { $0.id == id }) else { return nil }
        return PersonEditorViewModel(person: person, others: draft.bill.people.filter { $0.id != id }) { [draft] name, color in
            draft.update { bill in
                guard let index = bill.people.firstIndex(where: { $0.id == id }) else { return }
                bill.people[index].name = name
                bill.people[index].color = color
            }
        }
    }

    // MARK: - State

    private func setEntryError(_ error: String?) {
        guard error != entryError else { return }
        entryError = error
        state.entryError = error
    }

    private static func makeState(for bill: Bill, entryError: String?) -> State {
        let rows = bill.people.map { person in
            let itemCount = bill.items.filter { bill.assignees(of: $0.id).contains(person) }.count
            return PersonRow(
                id: person.id,
                name: person.name,
                initials: person.initials,
                color: person.color,
                detail: itemCount == 0 ? nil : String(inflecting: "On ^[\(itemCount) item](inflect: true)")
            )
        }
        return State(
            people: rows,
            entryError: entryError,
            continueSubtitle: rows.isEmpty ? nil : String(inflecting: "^[\(rows.count) person](inflect: true)"),
            canContinue: !rows.isEmpty
        )
    }
}

/// The rules for a person's name, shared by adding and editing so they can't drift apart.
enum PersonNameRules {
    /// Why `name` can't be used, or `nil` if it can. Names must be unique (ignoring case and
    /// accents), otherwise two "Sam" rows on the summary couldn't be told apart.
    static func error(for name: String, among people: [Person], excluding excludedID: Person.ID?) -> String? {
        let isTaken = people.contains { person in
            person.id != excludedID
                && person.name.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        }
        return isTaken ? String(localized: "\(name) is already in the split.") : nil
    }
}
