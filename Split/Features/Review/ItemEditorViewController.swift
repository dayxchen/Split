import Combine
import UIKit

final class ItemEditorViewController: FormSheetViewController {
    private let viewModel: ItemEditorViewModel
    private let nameField = FormFieldView(
        caption: String(localized: "Name"),
        placeholder: String(localized: "e.g. Margherita Pizza")
    )
    private let priceField = FormFieldView(
        caption: String(localized: "Price (use a minus sign for discounts)"),
        placeholder: "0.00"
    )
    private var cancellables = Set<AnyCancellable>()

    init(viewModel: ItemEditorViewModel) {
        self.viewModel = viewModel
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = viewModel.title

        nameField.textField.text = viewModel.initialName
        nameField.textField.autocapitalizationType = .words
        nameField.textField.returnKeyType = .next
        nameField.textField.addAction(UIAction { [weak self] _ in
            self?.priceField.textField.becomeFirstResponder()
        }, for: .editingDidEndOnExit)
        nameField.onTextChange { [weak self] in self?.viewModel.name = $0 }

        priceField.textField.text = viewModel.initialPriceText
        // Not .decimalPad: that keyboard has no minus key, and discounts are negative.
        priceField.textField.keyboardType = .numbersAndPunctuation
        priceField.textField.returnKeyType = .done
        priceField.textField.addAction(UIAction { [weak self] _ in
            self?.saveAndDismiss()
        }, for: .editingDidEndOnExit)
        priceField.onTextChange { [weak self] in self?.viewModel.priceText = $0 }

        stackView.addArrangedSubview(nameField)
        stackView.addArrangedSubview(priceField)

        viewModel.$canSave
            .sink { [weak self] in self?.setSaveEnabled($0) }
            .store(in: &cancellables)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        let field = viewModel.initialName.isEmpty ? nameField.textField : priceField.textField
        field.becomeFirstResponder()
    }

    override func save() {
        viewModel.save()
    }
}
