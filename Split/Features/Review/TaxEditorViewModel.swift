import Combine
import Foundation
import SplitKit

/// Validates the tax amount and shows what rate it works out to, which helps catch a
/// misread tax line (a 45% "tax" is clearly wrong).
@MainActor
final class TaxEditorViewModel {
    let initialText: String

    @Published var text: String
    @Published private(set) var canSave = false
    @Published private(set) var rateDescription: String?

    private let formatter: MoneyFormatter
    private let onSave: (Decimal) -> Void

    init(tax: Decimal, subtotal: Decimal, formatter: MoneyFormatter, onSave: @escaping (Decimal) -> Void) {
        self.initialText = formatter.editingString(from: tax)
        self.text = initialText
        self.formatter = formatter
        self.onSave = onSave

        let amounts = $text.map { formatter.amount(from: $0) }
        amounts
            .map { amount in amount.map { $0 >= 0 } ?? false }
            .assign(to: &$canSave)
        amounts
            .map { amount -> String? in
                guard let amount, amount >= 0, subtotal > 0 else { return nil }
                let rate = (amount / subtotal * 100).rounded(toPlaces: 2)
                return String(localized: "\(formatter.percentString(rate)) of the \(formatter.string(from: subtotal)) subtotal")
            }
            .assign(to: &$rateDescription)
    }

    func save() {
        guard canSave, let amount = formatter.amount(from: text) else { return }
        onSave(amount)
    }
}
