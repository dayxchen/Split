import Combine
import Foundation
import SplitKit

/// Drives the Summary screen: what each person owes, with the breakdown behind it, and the
/// text to share.
@MainActor
final class SummaryViewModel {
    /// One line of a person's breakdown.
    struct Line: Hashable, Identifiable {
        enum Kind: Hashable {
            case item(LineItem.ID)
            case tax
            case tip
        }

        /// Unique across the whole screen, because a shared item appears under every
        /// person sharing it.
        struct ID: Hashable {
            let person: Person.ID
            let kind: Kind
        }

        let id: ID
        let title: String
        /// "Shared by 3" for shared items; for tax and tip, the share of the bill's total.
        let detail: String?
        let amount: String
    }

    struct PersonSummary: Hashable, Identifiable {
        let id: Person.ID
        let name: String
        let initials: String
        let color: PersonColor
        let total: String
        /// "2 items · tax and tip $3.40", visible while the breakdown is collapsed.
        let detail: String
        let lines: [Line]
        let accessibilityLabel: String
    }

    struct State: Equatable {
        var title: String
        var total: String
        /// "The Corner Diner · split between 3 people"
        var subtitle: String
        var people: [PersonSummary]
        /// How tax and tip were split, shown under the people.
        var footnote: String?
        /// Set when the bill can't be split (an item lost its people); the screen shows it
        /// instead of the list.
        var errorMessage: String?
        var shareText: String?
    }

    @Published private(set) var state: State
    /// Called when the user is finished with this split. Set by the coordinator.
    var onDone: (() -> Void)?

    private let draft: BillDraft
    private var cancellables = Set<AnyCancellable>()

    init(draft: BillDraft, calculator: SplitCalculator, formatter: MoneyFormatter) {
        self.draft = draft
        self.state = Self.makeState(for: draft.bill, calculator: calculator, formatter: formatter)

        draft.$bill
            .dropFirst()
            .sink { [weak self] bill in
                self?.state = Self.makeState(for: bill, calculator: calculator, formatter: formatter)
            }
            .store(in: &cancellables)
    }

    func doneTapped() {
        onDone?()
    }

    // MARK: - State

    private static func makeState(for bill: Bill, calculator: SplitCalculator, formatter: MoneyFormatter) -> State {
        let result: SplitResult
        do {
            result = try calculator.split(bill)
        } catch {
            return State(
                title: bill.title,
                total: formatter.string(from: bill.total),
                subtitle: bill.title,
                people: [],
                footnote: nil,
                errorMessage: message(for: error),
                shareText: nil
            )
        }

        let people = result.shares.map { share in
            makePersonSummary(for: share, in: result, formatter: formatter)
        }

        var footnote: String?
        if result.tax != 0 || result.tip != 0 {
            footnote = String(localized: "Tax and tip are shared in proportion to what each person ordered, so a bigger order pays a bigger share. Every amount is rounded to the cent, and the shares add up to exactly \(formatter.string(from: result.total)).")
        }

        return State(
            title: bill.title,
            total: formatter.string(from: result.total),
            subtitle: String(inflecting: "\(bill.title) · split between ^[\(result.shares.count) person](inflect: true)"),
            people: people,
            footnote: footnote,
            errorMessage: nil,
            shareText: SummaryTextFormatter(formatter: formatter).text(for: result, title: bill.title, date: bill.createdAt)
        )
    }

    private static func makePersonSummary(for share: PersonShare, in result: SplitResult, formatter: MoneyFormatter) -> PersonSummary {
        let person = share.person
        var lines = share.portions.map { portion in
            Line(
                id: Line.ID(person: person.id, kind: .item(portion.item.id)),
                title: portion.item.displayName,
                detail: portion.isShared
                    ? String(localized: "Shared by \(portion.sharedWith) · \(formatter.string(from: portion.item.price)) in all")
                    : nil,
                amount: formatter.string(from: portion.amount)
            )
        }
        if result.tax != 0 {
            lines.append(Line(
                id: Line.ID(person: person.id, kind: .tax),
                title: String(localized: "Tax"),
                detail: String(localized: "Share of \(formatter.string(from: result.tax))"),
                amount: formatter.string(from: share.tax)
            ))
        }
        if result.tip != 0 {
            lines.append(Line(
                id: Line.ID(person: person.id, kind: .tip),
                title: String(localized: "Tip"),
                detail: String(localized: "Share of \(formatter.string(from: result.tip))"),
                amount: formatter.string(from: share.tip)
            ))
        }

        let itemCount = String(inflecting: "^[\(share.portions.count) item](inflect: true)")
        let extras = share.tax + share.tip
        let detail = extras == 0
            ? itemCount
            : String(localized: "\(itemCount) · tax and tip \(formatter.string(from: extras))")
        let total = formatter.string(from: share.total)

        return PersonSummary(
            id: person.id,
            name: person.name,
            initials: person.initials,
            color: person.color,
            total: total,
            detail: detail,
            lines: lines,
            accessibilityLabel: String(localized: "\(person.name) owes \(total). \(detail)")
        )
    }

    private static func message(for error: SplitError) -> String {
        switch error {
        case .noPeople:
            String(localized: "Add at least one person to see who owes what.")
        case .unassignedItems:
            String(localized: "Some items aren't assigned to anyone yet. Go back and assign them to see who owes what.")
        }
    }
}
