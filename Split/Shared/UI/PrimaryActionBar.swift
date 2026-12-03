import UIKit

/// The full-width button pinned to the bottom of each step in the split flow
/// ("Add People", "Assign Items", …). Keeping it in one view gives every step the same
/// look and Dynamic Type behavior.
final class PrimaryActionBar: UIView {
    var onTap: (() -> Void)?

    private let button = UIButton(type: .system)
    private let separator = UIView()
    private lazy var separatorHeight = separator.heightAnchor.constraint(equalToConstant: 1)

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .systemGroupedBackground

        separator.backgroundColor = .separator
        separator.translatesAutoresizingMaskIntoConstraints = false
        addSubview(separator)

        var configuration = UIButton.Configuration.filled()
        configuration.buttonSize = .large
        configuration.cornerStyle = .large
        configuration.titleAlignment = .center
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var attributes = attributes
            attributes.font = UIFont.preferredFont(forTextStyle: .headline)
            return attributes
        }
        configuration.subtitleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var attributes = attributes
            attributes.font = UIFont.preferredFont(forTextStyle: .footnote)
            return attributes
        }
        button.configuration = configuration
        button.addAction(UIAction { [weak self] _ in self?.onTap?() }, for: .primaryActionTriggered)
        button.translatesAutoresizingMaskIntoConstraints = false
        addSubview(button)

        NSLayoutConstraint.activate([
            separator.topAnchor.constraint(equalTo: topAnchor),
            separator.leadingAnchor.constraint(equalTo: leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: trailingAnchor),
            separatorHeight,

            button.topAnchor.constraint(equalTo: topAnchor, constant: 12),
            button.leadingAnchor.constraint(equalTo: readableContentGuide.leadingAnchor),
            button.trailingAnchor.constraint(equalTo: readableContentGuide.trailingAnchor),
            button.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor, constant: -8),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func layoutSubviews() {
        super.layoutSubviews()
        separatorHeight.constant = 1 / max(traitCollection.displayScale, 1)   // one physical pixel
    }

    func update(title: String, subtitle: String? = nil, isEnabled: Bool) {
        button.configuration?.title = title
        button.configuration?.subtitle = subtitle
        button.isEnabled = isEnabled
    }
}
