import Combine
import Foundation
import SplitKit

/// The tip form: a percentage (with quick picks) or a fixed amount, with a live preview of
/// what the tip comes to.
@MainActor
final class TipEditorViewModel {
    enum Mode: Int, CaseIterable {
        case percent
        case amount

        var title: String {
            switch self {
            case .percent: String(localized: "Percent")
            case .amount: String(localized: "Amount")
            }
        }
    }

    let presets: [Decimal] = [15, 18, 20, 25]

    @Published private(set) var mode: Mode
    @Published var text: String
    @Published private(set) var canSave = false
    @Published private(set) var preview: String?

    private let subtotal: Decimal
    private let formatter: MoneyFormatter
    private let onSave: (TipRule) -> Void

    init(tip: TipRule, subtotal: Decimal, formatter: MoneyFormatter, onSave: @escaping (TipRule) -> Void) {
        self.subtotal = subtotal
        self.formatter = formatter
        self.onSave = onSave
        switch tip {
        case .percent(let percent):
            mode = .percent
            text = Self.plainNumber(percent, formatter: formatter)
        case .amount(let amount):
            mode = .amount
            text = amount == 0 ? "" : formatter.editingString(from: amount)
        }

        let rules = Publishers.CombineLatest($mode, $text)
            .map { mode, text in Self.rule(mode: mode, text: text, formatter: formatter) }
        rules
            .map { $0 != nil }
            .assign(to: &$canSave)
        rules
            .map { rule -> String? in
                guard let rule else { return nil }
                let amount = formatter.string(from: rule.amount(onSubtotal: subtotal))
                return switch rule {
                case .percent: String(localized: "Tip: \(amount) on the \(formatter.string(from: subtotal)) subtotal, before tax")
                case .amount: String(localized: "Tip: \(amount), split in proportion to what each person ordered")
                }
            }
            .assign(to: &$preview)
    }

    /// Switches mode, converting the current value so the tip doesn't jump: 18% of $50
    /// becomes "9.00" in amount mode, and back.
    func setMode(_ newMode: Mode) {
        guard newMode != mode else { return }
        let current = Self.rule(mode: mode, text: text, formatter: formatter)
        mode = newMode
        guard let current else { text = ""; return }

        switch newMode {
        case .amount:
            text = formatter.editingString(from: current.amount(onSubtotal: subtotal))
        case .percent:
            guard subtotal > 0 else { text = ""; return }
            let percent = (current.amount(onSubtotal: subtotal) / subtotal * 100).rounded(toPlaces: 1)
            text = Self.plainNumber(percent, formatter: formatter)
        }
    }

    func selectPreset(_ percent: Decimal) {
        mode = .percent
        text = Self.plainNumber(percent, formatter: formatter)
    }

    func presetTitle(_ percent: Decimal) -> String {
        formatter.percentString(percent)
    }

    func isPresetSelected(_ percent: Decimal) -> Bool {
        mode == .percent && Self.rule(mode: mode, text: text, formatter: formatter) == .percent(percent)
    }

    func save() {
        guard let rule = Self.rule(mode: mode, text: text, formatter: formatter) else { return }
        onSave(rule)
    }

    // MARK: - Helpers

    private static func rule(mode: Mode, text: String, formatter: MoneyFormatter) -> TipRule? {
        // An empty field means no tip, which is a valid choice.
        if text.trimmingCharacters(in: .whitespaces).isEmpty { return .noTip }
        switch mode {
        case .percent:
            guard let percent = formatter.percent(from: text), percent <= 100 else { return nil }
            return .percent(percent)
        case .amount:
            guard let amount = formatter.amount(from: text), amount >= 0 else { return nil }
            return .amount(amount)
        }
    }

    private static func plainNumber(_ value: Decimal, formatter: MoneyFormatter) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)).grouping(.never).locale(formatter.locale))
    }
}
