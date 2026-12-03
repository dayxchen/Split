import Foundation
import SplitKit
import Testing
@testable import Split

@MainActor
@Suite("ReviewViewModel")
struct ReviewViewModelTests {
    private func makeViewModel(
        items: [LineItem] = [],
        tax: Decimal = 0,
        tip: TipRule = .noTip,
        receiptSubtotal: Decimal? = nil
    ) -> (ReviewViewModel, BillDraft) {
        let draft = BillDraft(bill: Bill(title: "Dinner", items: items, tax: tax, tip: tip))
        let viewModel = ReviewViewModel(draft: draft, receiptSubtotal: receiptSubtotal, formatter: .unitedStates)
        return (viewModel, draft)
    }

    @Test("State shows items, totals and tip detail")
    func initialState() {
        let (viewModel, _) = makeViewModel(
            items: [
                LineItem(name: "Coffee", quantity: 2, price: dec("5.00")),
                LineItem(name: "Coupon", price: dec("-1.00")),
            ],
            tax: dec("0.33"),
            tip: .percent(20)
        )

        let state = viewModel.state
        #expect(state.items.map(\.name) == ["2× Coffee", "Coupon"])
        #expect(state.items.map(\.price) == ["$5.00", "-$1.00"])
        #expect(state.items.map(\.isDiscount) == [false, true])
        #expect(state.subtotal == "$4.00")
        #expect(state.tax == "$0.33")
        #expect(state.tip == "$0.80")
        #expect(state.tipDetail == "20%")
        #expect(state.total == "$5.13")
        #expect(state.canContinue)
    }

    @Test("Tip detail reads None for no tip and Fixed amount otherwise")
    func tipDetail() {
        #expect(makeViewModel().0.state.tipDetail == "None")
        #expect(makeViewModel(tip: .amount(dec("5"))).0.state.tipDetail == "Fixed amount")
    }

    @Test("Can't continue without items")
    func emptyBill() {
        var continued = false
        let (viewModel, _) = makeViewModel()
        viewModel.onContinue = { continued = true }

        viewModel.continueTapped()

        #expect(!viewModel.state.canContinue)
        #expect(!continued)
    }

    @Test("Continue calls the coordinator when there are items")
    func continueWithItems() {
        var continued = false
        let (viewModel, _) = makeViewModel(items: [LineItem(name: "Tea", price: dec("3.00"))])
        viewModel.onContinue = { continued = true }

        viewModel.continueTapped()

        #expect(continued)
    }

    @Test("Adding, editing and deleting items updates the shared draft and the state")
    func editItems() throws {
        let (viewModel, draft) = makeViewModel()

        let add = viewModel.makeItemEditor(for: nil)
        add.name = "  Burger  "
        add.priceText = "14.5"
        add.save()

        let burger = try #require(draft.bill.items.first)
        #expect(burger.name == "Burger")
        #expect(burger.price == dec("14.50"))
        #expect(viewModel.state.total == "$14.50")

        let edit = viewModel.makeItemEditor(for: burger.id)
        #expect(edit.initialName == "Burger")
        #expect(edit.initialPriceText == "14.50")
        edit.priceText = "16"
        edit.save()
        #expect(draft.bill.items.map(\.price) == [dec("16.00")])
        #expect(draft.bill.items.first?.id == burger.id)

        viewModel.deleteItem(id: burger.id)
        #expect(draft.bill.items.isEmpty)
        #expect(viewModel.state.items.isEmpty)
    }

    @Test("Warns when items don't match the scanned subtotal, and clears once fixed")
    func subtotalWarning() throws {
        let (viewModel, _) = makeViewModel(
            items: [LineItem(name: "Burger", price: dec("12.00"))],
            receiptSubtotal: dec("16.00")
        )
        let warning = try #require(viewModel.state.warning)
        #expect(warning.contains("$12.00"))
        #expect(warning.contains("$16.00"))

        let add = viewModel.makeItemEditor(for: nil)
        add.name = "Fries"
        add.priceText = "4.00"
        add.save()

        #expect(viewModel.state.warning == nil)
    }

    @Test("Manual entry never shows a subtotal warning")
    func noWarningForManualEntry() {
        let (viewModel, _) = makeViewModel(items: [LineItem(name: "Burger", price: dec("12.00"))])
        #expect(viewModel.state.warning == nil)
    }

    @Test("Renaming trims whitespace and ignores blank names")
    func rename() {
        let (viewModel, draft) = makeViewModel()
        viewModel.rename(to: "  Birthday dinner ")
        #expect(draft.bill.title == "Birthday dinner")
        viewModel.rename(to: "   ")
        #expect(draft.bill.title == "Birthday dinner")
    }

    @Test("Tax editor saves the amount and shows the rate")
    func taxEditor() {
        let (viewModel, draft) = makeViewModel(items: [LineItem(name: "Pasta", price: dec("40.00"))])
        let editor = viewModel.makeTaxEditor()

        editor.text = "3.30"
        #expect(editor.canSave)
        #expect(editor.rateDescription == "8.25% of the $40.00 subtotal")
        editor.save()
        #expect(draft.bill.tax == dec("3.30"))

        editor.text = "-1"
        #expect(!editor.canSave)
    }
}

@MainActor
@Suite("ItemEditorViewModel")
struct ItemEditorViewModelTests {
    @Test("Save needs a name and a valid price", arguments: [
        ("Burger", "14.50", true),
        ("Discount", "-5", true),
        ("", "14.50", false),
        ("   ", "14.50", false),
        ("Burger", "", false),
        ("Burger", "abc", false),
    ])
    func validation(name: String, price: String, canSave: Bool) {
        let editor = ItemEditorViewModel(item: nil, formatter: .unitedStates) { _, _ in }
        editor.name = name
        editor.priceText = price
        #expect(editor.canSave == canSave)
    }

    @Test("Save does nothing when invalid")
    func invalidSave() {
        var saved = false
        let editor = ItemEditorViewModel(item: nil, formatter: .unitedStates) { _, _ in saved = true }
        editor.save()
        #expect(!saved)
    }
}

@MainActor
@Suite("TipEditorViewModel")
struct TipEditorViewModelTests {
    private func makeEditor(tip: TipRule = .noTip, subtotal: String = "50.00", onSave: @escaping (TipRule) -> Void = { _ in }) -> TipEditorViewModel {
        TipEditorViewModel(tip: tip, subtotal: dec(subtotal), formatter: .unitedStates, onSave: onSave)
    }

    @Test("Starts in the bill's current mode")
    func initialMode() {
        #expect(makeEditor(tip: .percent(18)).mode == .percent)
        #expect(makeEditor(tip: .percent(18)).text == "18")
        #expect(makeEditor(tip: .amount(dec("7.5"))).mode == .amount)
        #expect(makeEditor(tip: .amount(dec("7.5"))).text == "7.50")
    }

    @Test("Presets select a percentage and preview the amount")
    func presets() {
        let editor = makeEditor(tip: .amount(dec("3.00")))
        editor.selectPreset(20)

        #expect(editor.mode == .percent)
        #expect(editor.isPresetSelected(20))
        #expect(!editor.isPresetSelected(18))
        #expect(editor.preview == "Tip: $10.00 on the $50.00 subtotal, before tax")
    }

    @Test("Switching mode converts the value so the tip doesn't change")
    func modeConversion() {
        let editor = makeEditor(tip: .percent(18))
        editor.setMode(.amount)
        #expect(editor.text == "9.00")

        editor.text = "12.50"
        editor.setMode(.percent)
        #expect(editor.text == "25")
    }

    @Test("Saves the chosen rule; empty means no tip")
    func save() {
        var saved: TipRule?
        let editor = makeEditor { saved = $0 }

        editor.selectPreset(15)
        editor.save()
        #expect(saved == .percent(15))

        editor.setMode(.amount)
        editor.text = ""
        editor.save()
        #expect(saved == .noTip)
    }

    @Test("Rejects percentages over 100 and negative amounts")
    func validation() {
        let editor = makeEditor(tip: .percent(18))
        editor.text = "150"
        #expect(!editor.canSave)
        editor.setMode(.amount)
        editor.text = "-2"
        #expect(!editor.canSave)
    }
}
