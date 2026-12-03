import Combine
import UIKit

final class TipEditorViewController: FormSheetViewController {
    private let viewModel: TipEditorViewModel
    private let modeControl = UISegmentedControl()
    private let presetStack = UIStackView()
    private let valueField = FormFieldView(caption: String(localized: "Tip"), placeholder: "")
    private let previewLabel = UILabel()
    private var cancellables = Set<AnyCancellable>()

    init(viewModel: TipEditorViewModel) {
        self.viewModel = viewModel
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = String(localized: "Tip")

        for mode in TipEditorViewModel.Mode.allCases {
            modeControl.insertSegment(
                action: UIAction(title: mode.title) { [weak self] _ in self?.viewModel.setMode(mode) },
                at: mode.rawValue,
                animated: false
            )
        }

        presetStack.distribution = .fillEqually
        presetStack.spacing = 8
        for percent in viewModel.presets {
            presetStack.addArrangedSubview(makePresetButton(percent: percent))
        }
        // Four buttons in a row don't fit at accessibility text sizes; stack them instead.
        updatePresetAxis()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (self: Self, _) in
            self.updatePresetAxis()
        }

        valueField.textField.text = viewModel.text
        valueField.textField.keyboardType = .decimalPad
        valueField.onTextChange { [weak self] in self?.viewModel.text = $0 }

        previewLabel.font = .preferredFont(forTextStyle: .footnote)
        previewLabel.textColor = .secondaryLabel
        previewLabel.adjustsFontForContentSizeCategory = true
        previewLabel.numberOfLines = 0

        [modeControl, presetStack, valueField, previewLabel].forEach(stackView.addArrangedSubview)
        stackView.setCustomSpacing(8, after: valueField)

        viewModel.$mode
            .sink { [weak self] in self?.render(mode: $0) }
            .store(in: &cancellables)
        viewModel.$text
            .sink { [weak self] text in
                guard let self else { return }
                // Only overwrite the field when the change came from the view model (a preset
                // or mode switch); rewriting it while the user types would move the cursor.
                if valueField.textField.text != text { valueField.textField.text = text }
                updatePresetSelection()
            }
            .store(in: &cancellables)
        viewModel.$canSave
            .sink { [weak self] in self?.setSaveEnabled($0) }
            .store(in: &cancellables)
        viewModel.$preview
            .sink { [weak self] in self?.previewLabel.text = $0 }
            .store(in: &cancellables)
    }

    override func save() {
        viewModel.save()
    }

    private func render(mode: TipEditorViewModel.Mode) {
        modeControl.selectedSegmentIndex = mode.rawValue
        presetStack.isHidden = mode != .percent
        switch mode {
        case .percent:
            valueField.caption = String(localized: "Percent of the subtotal")
            valueField.textField.placeholder = String(localized: "e.g. 18")
        case .amount:
            valueField.caption = String(localized: "Tip amount")
            valueField.textField.placeholder = "0.00"
        }
        updatePresetSelection()
    }

    private func updatePresetAxis() {
        presetStack.axis = traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? .vertical : .horizontal
    }

    private func makePresetButton(percent: Decimal) -> UIButton {
        var configuration = UIButton.Configuration.gray()
        configuration.title = viewModel.presetTitle(percent)
        configuration.cornerStyle = .capsule
        let button = UIButton(configuration: configuration, primaryAction: UIAction { [weak self] _ in
            self?.viewModel.selectPreset(percent)
        })
        button.configurationUpdateHandler = { [weak self] button in
            guard let self else { return }
            let isSelected = viewModel.isPresetSelected(percent)
            var configuration = isSelected ? UIButton.Configuration.filled() : UIButton.Configuration.gray()
            configuration.title = viewModel.presetTitle(percent)
            configuration.cornerStyle = .capsule
            button.configuration = configuration
            button.accessibilityTraits = isSelected ? [.button, .selected] : .button
        }
        return button
    }

    private func updatePresetSelection() {
        for case let button as UIButton in presetStack.arrangedSubviews {
            button.setNeedsUpdateConfiguration()
        }
    }
}
