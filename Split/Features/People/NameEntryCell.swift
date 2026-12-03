import UIKit

/// The "Add a person" row at the top of the People list: a text field with an Add button.
///
/// Return adds the name and keeps the keyboard up, so a table of six can be entered in one
/// go: type, Return, type, Return.
final class NameEntryCell: UICollectionViewListCell, UITextFieldDelegate {
    /// Called with the typed name. Returns `true` if it was added, which clears the field.
    var onSubmit: ((String) -> Bool)?
    var onTextChange: (() -> Void)?

    let textField = UITextField()
    private let addButton = UIButton(type: .system)
    private let errorLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)

        let icon = UIImageView(image: UIImage(systemName: "person.crop.circle.badge.plus"))
        icon.tintColor = .tintColor
        icon.preferredSymbolConfiguration = UIImage.SymbolConfiguration(textStyle: .title2)
        icon.setContentHuggingPriority(.required, for: .horizontal)
        icon.isAccessibilityElement = false

        textField.placeholder = String(localized: "Add a person")
        textField.accessibilityLabel = String(localized: "Name of a person to add")
        textField.font = .preferredFont(forTextStyle: .body)
        textField.adjustsFontForContentSizeCategory = true
        textField.autocapitalizationType = .words
        textField.autocorrectionType = .no
        textField.textContentType = .name
        textField.returnKeyType = .next
        textField.enablesReturnKeyAutomatically = true
        textField.clearButtonMode = .whileEditing
        textField.delegate = self
        textField.addAction(UIAction { [weak self] _ in self?.textChanged() }, for: .editingChanged)

        var buttonConfiguration = UIButton.Configuration.borderedTinted()
        buttonConfiguration.title = String(localized: "Add")
        buttonConfiguration.cornerStyle = .capsule
        addButton.configuration = buttonConfiguration
        addButton.isEnabled = false
        addButton.setContentHuggingPriority(.required, for: .horizontal)
        addButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        addButton.addAction(UIAction { [weak self] _ in self?.submit() }, for: .primaryActionTriggered)

        let row = UIStackView(arrangedSubviews: [icon, textField, addButton])
        row.spacing = 12
        row.alignment = .center

        errorLabel.font = .preferredFont(forTextStyle: .footnote)
        errorLabel.adjustsFontForContentSizeCategory = true
        errorLabel.textColor = .systemRed
        errorLabel.numberOfLines = 0
        errorLabel.isHidden = true

        let stack = UIStackView(arrangedSubviews: [row, errorLabel])
        stack.axis = .vertical
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)

        let margins = contentView.layoutMarginsGuide
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: margins.topAnchor),
            stack.bottomAnchor.constraint(equalTo: margins.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: margins.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: margins.trailingAnchor),
            textField.heightAnchor.constraint(greaterThanOrEqualToConstant: 32),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Shows or hides the error under the field. The collection view resizes the cell
    /// because self-sizing invalidation includes constraint changes.
    func setError(_ error: String?) {
        guard errorLabel.text != error else { return }
        errorLabel.text = error
        errorLabel.isHidden = error == nil
        if let error {
            UIAccessibility.post(notification: .announcement, argument: error)
        }
    }

    private func textChanged() {
        addButton.isEnabled = !(textField.text ?? "").trimmingCharacters(in: .whitespaces).isEmpty
        onTextChange?()
    }

    private func submit() {
        guard onSubmit?(textField.text ?? "") == true else { return }
        textField.text = ""
        addButton.isEnabled = false
    }

    // MARK: - UITextFieldDelegate

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        submit()
        return false   // keep the keyboard up for the next name
    }
}
