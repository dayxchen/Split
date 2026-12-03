import Combine
import UIKit

final class TaxEditorViewController: FormSheetViewController {
    private let viewModel: TaxEditorViewModel
    private let amountField = FormFieldView(caption: String(localized: "Tax amount"), placeholder: "0.00")
    private let rateLabel = UILabel()
    private var cancellables = Set<AnyCancellable>()

    init(viewModel: TaxEditorViewModel) {
        self.viewModel = viewModel
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = String(localized: "Tax")

        amountField.textField.text = viewModel.initialText
        amountField.textField.keyboardType = .decimalPad
        amountField.onTextChange { [weak self] in self?.viewModel.text = $0 }

        rateLabel.font = .preferredFont(forTextStyle: .footnote)
        rateLabel.textColor = .secondaryLabel
        rateLabel.adjustsFontForContentSizeCategory = true
        rateLabel.numberOfLines = 0

        stackView.addArrangedSubview(amountField)
        stackView.addArrangedSubview(rateLabel)
        stackView.setCustomSpacing(8, after: amountField)

        viewModel.$canSave
            .sink { [weak self] in self?.setSaveEnabled($0) }
            .store(in: &cancellables)
        viewModel.$rateDescription
            .sink { [weak self] in self?.rateLabel.text = $0 }
            .store(in: &cancellables)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        amountField.textField.becomeFirstResponder()
    }

    override func save() {
        viewModel.save()
    }
}
