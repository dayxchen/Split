import Combine
import SplitKit
import UIKit

/// Edits a person's name and color.
final class PersonEditorViewController: FormSheetViewController {
    private let viewModel: PersonEditorViewModel
    private let avatar = PersonAvatarView(diameter: 64)
    private let nameField = FormFieldView(caption: String(localized: "Name"), placeholder: String(localized: "Name"))
    private let errorLabel = UILabel()
    private var swatches: [PersonColor: UIButton] = [:]
    /// Kept here rather than read from the view model: `@Published` publishes in `willSet`,
    /// so inside a sink the view model still holds the old value.
    private var selectedColor: PersonColor
    private var cancellables = Set<AnyCancellable>()

    init(viewModel: PersonEditorViewModel) {
        self.viewModel = viewModel
        self.selectedColor = viewModel.color
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = String(localized: "Edit Person")

        let avatarRow = UIStackView(arrangedSubviews: [avatar])
        avatarRow.alignment = .center
        avatarRow.axis = .vertical

        nameField.textField.text = viewModel.initialName
        nameField.textField.autocapitalizationType = .words
        nameField.textField.textContentType = .name
        nameField.textField.returnKeyType = .done
        nameField.textField.addAction(UIAction { [weak self] _ in self?.saveAndDismiss() }, for: .editingDidEndOnExit)
        nameField.onTextChange { [weak self] in self?.viewModel.name = $0 }

        errorLabel.font = .preferredFont(forTextStyle: .footnote)
        errorLabel.adjustsFontForContentSizeCategory = true
        errorLabel.textColor = .systemRed
        errorLabel.numberOfLines = 0

        let nameStack = UIStackView(arrangedSubviews: [nameField, errorLabel])
        nameStack.axis = .vertical
        nameStack.spacing = 6

        stackView.addArrangedSubview(avatarRow)
        stackView.addArrangedSubview(nameStack)
        stackView.addArrangedSubview(makeColorPicker())

        viewModel.$canSave
            .sink { [weak self] in self?.setSaveEnabled($0) }
            .store(in: &cancellables)
        viewModel.$nameError
            .sink { [weak self] error in
                self?.errorLabel.text = error
                self?.errorLabel.isHidden = error == nil
            }
            .store(in: &cancellables)
        Publishers.CombineLatest(viewModel.$name, viewModel.$color)
            .sink { [weak self] name, color in self?.render(name: name, color: color) }
            .store(in: &cancellables)
    }

    override func save() {
        viewModel.save()
    }

    // MARK: - Color picker

    private func makeColorPicker() -> UIView {
        let caption = UILabel()
        caption.text = String(localized: "Color")
        caption.font = .preferredFont(forTextStyle: .footnote)
        caption.textColor = .secondaryLabel
        caption.adjustsFontForContentSizeCategory = true

        // Two rows of four, so each swatch stays a comfortable tap target on small phones.
        let rows = stride(from: 0, to: viewModel.colors.count, by: 4).map { start in
            let buttons = viewModel.colors[start..<min(start + 4, viewModel.colors.count)].map(makeSwatch)
            let row = UIStackView(arrangedSubviews: buttons)
            row.distribution = .fillEqually
            row.spacing = 12
            return row
        }
        let grid = UIStackView(arrangedSubviews: rows)
        grid.axis = .vertical
        grid.spacing = 12

        let stack = UIStackView(arrangedSubviews: [caption, grid])
        stack.axis = .vertical
        stack.spacing = 8
        return stack
    }

    private func makeSwatch(for color: PersonColor) -> UIButton {
        var configuration = UIButton.Configuration.filled()
        configuration.baseBackgroundColor = color.uiColor
        configuration.cornerStyle = .capsule
        configuration.buttonSize = .large
        let button = UIButton(configuration: configuration, primaryAction: UIAction { [weak self] _ in
            self?.viewModel.color = color
        })
        button.configurationUpdateHandler = { [weak self] button in
            let isSelected = self?.selectedColor == color
            button.configuration?.image = isSelected ? UIImage(systemName: "checkmark") : nil
            button.configuration?.baseForegroundColor = color.foregroundColor
            button.accessibilityTraits = isSelected ? [.button, .selected] : .button
        }
        button.accessibilityLabel = color.localizedName
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        swatches[color] = button
        return button
    }

    private func render(name: String, color: PersonColor) {
        selectedColor = color
        avatar.configure(initials: Person(name: name, color: color).initials, color: color)
        for button in swatches.values {
            button.setNeedsUpdateConfiguration()
        }
    }
}
