import Combine
import Foundation
import SplitKit

/// Drives the Review screen: the editable list of items, plus tax, tip and totals.
@MainActor
final class ReviewViewModel {
    struct ItemRow: Hashable, Identifiable {
        let id: LineItem.ID
        let name: String
        let price: String
        let isDiscount: Bool
    }

    struct State: Equatable {
        var title: String
        var items: [ItemRow]
        var subtotal: String
        var tax: String
        var tip: String
        /// "18%" or "Fixed amount", shown under the tip value.
        var tipDetail: String
        var total: String
        /// Set when the items don't add up to the subtotal printed on the receipt.
        var warning: String?
        var continueSubtitle: String?
        var canContinue: Bool
    }

    @Published private(set) var state: State
    /// Called when the user moves on to adding people. Set by the coordinator.
    var onContinue: (() -> Void)?

    private let draft: BillDraft
    private let receiptSubtotal: Decimal?
    private let formatter: MoneyFormatter
    private var cancellables = Set<AnyCancellable>()

    /// - Parameter receiptSubtotal: The subtotal printed on a scanned receipt, if there was
    ///   one, to warn when the parsed items don't add up to it. `nil` for manual entry.
    init(draft: BillDraft, receiptSubtotal: Decimal?, formatter: MoneyFormatter) {
        self.draft = draft
        self.receiptSubtotal = receiptSubtotal
        self.formatter = formatter
        self.state = Self.makeState(for: draft.bill, receiptSubtotal: receiptSubtotal, formatter: formatter)

        draft.$bill
            .dropFirst()
            .sink { [weak self] bill in
                guard let self else { return }
                state = Self.makeState(for: bill, receiptSubtotal: receiptSubtotal, formatter: formatter)
            }
            .store(in: &cancellables)
    }

    // MARK: - Actions

    func deleteItem(id: LineItem.ID) {
        draft.update { $0.removeItem(id: id) }
    }

    func rename(to title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        draft.update { $0.title = trimmed }
    }

    var title: String { draft.bill.title }

    func continueTapped() {
        guard state.canContinue else { return }
        onContinue?()
    }

    // MARK: - Editors

    /// An editor for an existing item, or for a new one when `id` is `nil`.
    func makeItemEditor(for id: LineItem.ID?) -> ItemEditorViewModel {
        let existing = id.flatMap { id in draft.bill.items.first { $0.id == id } }
        return ItemEditorViewModel(item: existing, formatter: formatter) { [draft] name, price in
            draft.update { bill in
                if let existing, let index = bill.items.firstIndex(where: { $0.id == existing.id }) {
                    bill.items[index].name = name
                    bill.items[index].price = price
                } else {
                    bill.items.append(LineItem(name: name, price: price))
                }
            }
        }
    }

    func makeTaxEditor() -> TaxEditorViewModel {
        TaxEditorViewModel(tax: draft.bill.tax, subtotal: draft.bill.subtotal, formatter: formatter) { [draft] tax in
            draft.update { $0.tax = tax }
        }
    }

    func makeTipEditor() -> TipEditorViewModel {
        TipEditorViewModel(tip: draft.bill.tip, subtotal: draft.bill.subtotal, formatter: formatter) { [draft] tip in
            draft.update { $0.tip = tip }
        }
    }

    // MARK: - State

    private static func makeState(for bill: Bill, receiptSubtotal: Decimal?, formatter: MoneyFormatter) -> State {
        let items = bill.items.map { item in
            ItemRow(
                id: item.id,
                name: item.quantity > 1
                    ? String(localized: "\(item.quantity)× \(item.name)", comment: "Quantity and item name, e.g. 2× Coffee")
                    : item.name,
                price: formatter.string(from: item.price),
                isDiscount: item.price < 0
            )
        }

        let tipDetail: String = switch bill.tip {
        case .percent(let percent): formatter.percentString(percent)
        case .amount(let amount) where amount == 0: String(localized: "None")
        case .amount: String(localized: "Fixed amount")
        }

        var warning: String?
        if let receiptSubtotal, !bill.items.isEmpty, bill.subtotal != receiptSubtotal {
            warning = String(
                localized: "Items add up to \(formatter.string(from: bill.subtotal)), but the receipt says \(formatter.string(from: receiptSubtotal)). Check for a missing or misread line."
            )
        }

        return State(
            title: bill.title,
            items: items,
            subtotal: formatter.string(from: bill.subtotal),
            tax: formatter.string(from: bill.tax.rounded()),
            tip: formatter.string(from: bill.tipAmount),
            tipDetail: tipDetail,
            total: formatter.string(from: bill.total),
            warning: warning,
            continueSubtitle: bill.items.isEmpty
                ? nil
                : String(inflecting: "^[\(bill.items.count) item](inflect: true) · \(formatter.string(from: bill.total))"),
            canContinue: !bill.items.isEmpty
        )
    }
}
