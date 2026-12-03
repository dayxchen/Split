import SplitKit
import UIKit

/// A colored circle with a person's initials. Its size follows Dynamic Type.
///
/// Decorative for VoiceOver: the person's name is always next to it, so reading the
/// initials too would only repeat it.
final class PersonAvatarView: UIView {
    private let label = UILabel()
    private let baseDiameter: CGFloat

    var initials: String = "" {
        didSet { label.text = initials }
    }

    var color: PersonColor = .blue {
        didSet { applyColor() }
    }

    init(diameter: CGFloat = 32) {
        self.baseDiameter = diameter
        super.init(frame: .zero)
        isAccessibilityElement = false
        clipsToBounds = true

        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.6
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: centerXAnchor),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, multiplier: 0.8),
        ])
        setContentHuggingPriority(.required, for: .horizontal)
        setContentHuggingPriority(.required, for: .vertical)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .vertical)

        applySize()
        applyColor()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (self: Self, _) in
            self.applySize()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(with person: Person) {
        initials = person.initials
        color = person.color
    }

    func configure(initials: String, color: PersonColor) {
        self.initials = initials
        self.color = color
    }

    private var diameter: CGFloat {
        UIFontMetrics(forTextStyle: .body).scaledValue(for: baseDiameter, compatibleWith: traitCollection)
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: diameter, height: diameter)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = bounds.height / 2
    }

    private func applySize() {
        label.font = .systemFont(ofSize: diameter * 0.4, weight: .semibold)
        invalidateIntrinsicContentSize()
    }

    private func applyColor() {
        backgroundColor = color.uiColor
        label.textColor = color.foregroundColor
    }
}
