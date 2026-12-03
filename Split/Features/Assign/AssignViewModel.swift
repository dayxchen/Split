import Combine
import Foundation
import SplitKit

/// Drives the Assign screen.
///
/// Assigning works like a paintbrush: pick a person, then tap each item they had. Tapping
/// an item again takes them off it, and an item tapped for several people is shared
/// evenly. With one person usually having two or three items, this takes far fewer taps
/// than opening a picker for every item.
@MainActor
final class AssignViewModel {
    struct PersonChip: Hashable, Identifiable {
        let id: Person.ID
        let name: String
        let initials: String
        let color: PersonColor
        /// Their items so far, before tax and tip: "$23.40".
        let amount: String
        let isSelected: Bool
    }

    struct ItemRow: Hashable, Identifiable {
        let id: LineItem.ID
        let name: String
        let price: String
        let assignees: [Person]
        /// "Ana", "Ana and Ben", "Everyone" or "Not assigned".
        let detail: String
        /// Whether the selected person is on this item; shown as a checkmark in their color.
        let includesSelectedPerson: Bool
        let accessibilityLabel: String
        let accessibilityHint: String

        var isAssigned: Bool { !assignees.isEmpty }
    }

    struct State: Equatable {
        var people: [PersonChip]
        var items: [ItemRow]
        var selectedPerson: PersonChip?
        var itemsHeader: String
        var unassignedCount: Int
        var continueSubtitle: String
        var canContinue: Bool
    }

    @Published private(set) var state: State
    /// Called when every item is assigned and the user moves on. Set by the coordinator.
    var onContinue: (() -> Void)?

    private let draft: BillDraft
    private let calculator: SplitCalculator
    private let formatter: MoneyFormatter
    private var selectedPersonID: Person.ID?
    private var cancellables = Set<AnyCancellable>()

    init(draft: BillDraft, calculator: SplitCalculator, formatter: MoneyFormatter) {
        self.draft = draft
        self.calculator = calculator
        self.formatter = formatter
        self.selectedPersonID = draft.bill.people.first?.id
        self.state = Self.makeState(
            for: draft.bill,
            selectedPersonID: selectedPersonID,
            calculator: calculator,
            formatter: formatter
        )

        draft.$bill
            .dropFirst()
            .sink { [weak self] bill in self?.rebuild(with: bill) }
            .store(in: &cancellables)
    }

    // MARK: - Actions

    func selectPerson(id: Person.ID) {
        guard id != selectedPersonID else { return }
        selectedPersonID = id
        rebuild(with: draft.bill)
    }

    /// Puts the selected person on the item, or takes them off it.
    /// - Returns: What changed, for VoiceOver to announce ("Ana added to Pizza").
    @discardableResult
    func itemTapped(id: LineItem.ID) -> String? {
        guard let personID = state.selectedPerson?.id else { return nil }
        return toggle(personID: personID, onItem: id)
    }

    /// - Returns: What changed, for VoiceOver to announce.
    @discardableResult
    func toggle(personID: Person.ID, onItem itemID: LineItem.ID) -> String? {
        draft.update { $0.toggle(personID, on: itemID) }

        let bill = draft.bill
        guard let person = bill.people.first(where: { $0.id == personID }),
              let item = bill.items.first(where: { $0.id == itemID }) else { return nil }
        return bill.assignees(of: itemID).contains(person)
            ? String(localized: "\(person.name) added to \(item.displayName)")
            : String(localized: "\(person.name) removed from \(item.displayName)")
    }

    func shareWithEveryone(itemID: LineItem.ID) {
        draft.update { $0.setAssignees(Set($0.people.map(\.id)), for: itemID) }
    }

    func clearAssignees(itemID: LineItem.ID) {
        draft.update { $0.setAssignees([], for: itemID) }
    }

    /// Shares every item nobody has claimed among the whole table: the usual fate of the
    /// appetizers and the pitcher.
    func shareUnassignedWithEveryone() {
        draft.update { bill in
            let everyone = Set(bill.people.map(\.id))
            for item in bill.unassignedItems {
                bill.setAssignees(everyone, for: item.id)
            }
        }
    }

    func clearAllAssignments() {
        draft.update { $0.assignments = [:] }
    }

    func continueTapped() {
        guard state.canContinue else { return }
        onContinue?()
    }

    // MARK: - State

    private func rebuild(with bill: Bill) {
        state = Self.makeState(
            for: bill,
            selectedPersonID: selectedPersonID,
            calculator: calculator,
            formatter: formatter
        )
        // Keeps the stored selection valid if the selected person was removed.
        selectedPersonID = state.selectedPerson?.id
    }

    private static func makeState(
        for bill: Bill,
        selectedPersonID: Person.ID?,
        calculator: SplitCalculator,
        formatter: MoneyFormatter
    ) -> State {
        let selected = bill.people.first { $0.id == selectedPersonID } ?? bill.people.first
        let amounts = runningSubtotals(for: bill, calculator: calculator)

        let chips = bill.people.map { person in
            PersonChip(
                id: person.id,
                name: person.name,
                initials: person.initials,
                color: person.color,
                amount: formatter.string(from: amounts[person.id] ?? 0),
                isSelected: person.id == selected?.id
            )
        }

        let items = bill.items.map { item in
            makeRow(for: item, in: bill, selected: selected, formatter: formatter)
        }

        let unassignedCount = items.count { !$0.isAssigned }
        return State(
            people: chips,
            items: items,
            selectedPerson: chips.first { $0.isSelected },
            itemsHeader: unassignedCount == 0
                ? String(localized: "Items")
                : String(inflecting: "Items · ^[\(unassignedCount) unassigned item](inflect: true)"),
            unassignedCount: unassignedCount,
            continueSubtitle: unassignedCount == 0
                ? String(localized: "Every item is assigned")
                : String(inflecting: "^[\(unassignedCount) item](inflect: true) left to assign"),
            canContinue: unassignedCount == 0 && !bill.people.isEmpty && !bill.items.isEmpty
        )
    }

    private static func makeRow(for item: LineItem, in bill: Bill, selected: Person?, formatter: MoneyFormatter) -> ItemRow {
        let assignees = bill.assignees(of: item.id)
        let names = assignees.map(\.name).formatted(.list(type: .and).locale(formatter.locale))
        let isEveryone = assignees.count == bill.people.count && bill.people.count > 1

        let detail: String
        let spokenDetail: String
        switch assignees.count {
        case 0:
            detail = String(localized: "Not assigned")
            spokenDetail = String(localized: "not assigned")
        case 1:
            detail = names
            spokenDetail = String(localized: "for \(names)")
        default:
            detail = isEveryone ? String(localized: "Everyone") : names
            spokenDetail = isEveryone
                ? String(localized: "shared by everyone")
                : String(localized: "shared by \(names)")
        }

        let name = item.displayName
        let price = formatter.string(from: item.price)
        let includesSelected = selected.map { assignees.contains($0) } ?? false

        let hint: String = if let selected {
            includesSelected
                ? String(localized: "Double-tap to remove \(selected.name).")
                : String(localized: "Double-tap to add \(selected.name).")
        } else {
            ""
        }

        return ItemRow(
            id: item.id,
            name: name,
            price: price,
            assignees: assignees,
            detail: detail,
            includesSelectedPerson: includesSelected,
            accessibilityLabel: "\(name), \(price), \(spokenDetail)",
            accessibilityHint: hint
        )
    }

    /// Each person's items so far, before tax and tip.
    ///
    /// Runs the real calculator on just the assigned items rather than adding up prices
    /// here, so the cents are split exactly as the summary will split them and the two
    /// screens never disagree by a penny.
    private static func runningSubtotals(for bill: Bill, calculator: SplitCalculator) -> [Person.ID: Decimal] {
        var assignedOnly = bill
        assignedOnly.items = bill.items.filter { bill.isAssigned($0.id) }
        assignedOnly.tax = 0
        assignedOnly.tip = .noTip
        guard let result = try? calculator.split(assignedOnly) else { return [:] }
        return Dictionary(uniqueKeysWithValues: result.shares.map { ($0.person.id, $0.subtotal) })
    }
}
