import Combine
import Foundation
import SplitKit

/// Validates the add/edit item form: a name is required, and the price must be a number
/// (negative for a discount).
@MainActor
final class ItemEditorViewModel {
    let title: String
    let initialName: String
    let initialPriceText: String

    @Published var name: String
    @Published var priceText: String
    @Published private(set) var canSave = false

    private let formatter: MoneyFormatter
    private let onSave: (String, Decimal) -> Void

    init(item: LineItem?, formatter: MoneyFormatter, onSave: @escaping (String, Decimal) -> Void) {
        self.title = item == nil ? String(localized: "Add Item") : String(localized: "Edit Item")
        self.initialName = item?.name ?? ""
        self.initialPriceText = item.map { formatter.editingString(from: $0.price) } ?? ""
        self.name = initialName
        self.priceText = initialPriceText
        self.formatter = formatter
        self.onSave = onSave

        Publishers.CombineLatest($name, $priceText)
            .map { name, priceText in
                !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    && formatter.amount(from: priceText) != nil
            }
            .assign(to: &$canSave)
    }

    func save() {
        guard canSave, let price = formatter.amount(from: priceText) else { return }
        onSave(name.trimmingCharacters(in: .whitespacesAndNewlines), price)
    }
}
