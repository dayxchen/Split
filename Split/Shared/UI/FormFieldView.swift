import UIKit

/// A caption above a rounded text field, styled like a grouped table cell.
final class FormFieldView: UIView {
    let textField = UITextField()
    private let captionLabel = UILabel()

    /// The caption above the field; also used as the field's VoiceOver label.
    var caption: String {
        get { captionLabel.text ?? "" }
        set {
            captionLabel.text = newValue
            textField.accessibilityLabel = newValue
        }
    }

    init(caption: String, placeholder: String) {
        super.init(frame: .zero)

        captionLabel.font = .preferredFont(forTextStyle: .footnote)
        captionLabel.textColor = .secondaryLabel
        captionLabel.adjustsFontForContentSizeCategory = true
        captionLabel.numberOfLines = 0

        textField.placeholder = placeholder
        textField.font = .preferredFont(forTextStyle: .body)
        textField.adjustsFontForContentSizeCategory = true
        textField.clearButtonMode = .whileEditing
        textField.translatesAutoresizingMaskIntoConstraints = false
        self.caption = caption

        let container = UIView()
        container.backgroundColor = .secondarySystemGroupedBackground
        container.layer.cornerRadius = 10
        container.layer.cornerCurve = .continuous
        container.addSubview(textField)

        let stack = UIStackView(arrangedSubviews: [captionLabel, container])
        stack.axis = .vertical
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),

            textField.topAnchor.constraint(equalTo: container.topAnchor, constant: 11),
            textField.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -11),
            textField.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 16),
            textField.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -12),
            container.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Calls `handler` with the new text on every edit.
    func onTextChange(_ handler: @escaping (String) -> Void) {
        textField.addAction(UIAction { [weak textField] _ in
            handler(textField?.text ?? "")
        }, for: .editingChanged)
    }
}
