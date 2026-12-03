import SplitKit
import UIKit

/// A person in the horizontal strip at the top of the Assign screen: avatar, name and
/// their running total. The selected person (the one items are being assigned to) gets a
/// tinted background and a ring in their color.
final class PersonChipCell: UICollectionViewCell {
    private let avatar = PersonAvatarView(diameter: 30)
    private let nameLabel = UILabel()
    private let amountLabel = UILabel()
    private let background = UIView()

    override init(frame: CGRect) {
        super.init(frame: frame)

        background.layer.cornerCurve = .continuous
        background.layer.cornerRadius = 14
        backgroundView = background

        nameLabel.font = .preferredFont(forTextStyle: .subheadline).withWeight(.semibold)
        nameLabel.adjustsFontForContentSizeCategory = true
        nameLabel.textColor = .label

        amountLabel.font = .monospacedDigits(forTextStyle: .caption1)
        amountLabel.adjustsFontForContentSizeCategory = true
        amountLabel.textColor = .secondaryLabel

        let labels = UIStackView(arrangedSubviews: [nameLabel, amountLabel])
        labels.axis = .vertical
        labels.spacing = 1

        let stack = UIStackView(arrangedSubviews: [avatar, labels])
        stack.spacing = 8
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 8),
            stack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -8),
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 8),
            stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -14),
        ])

        isAccessibilityElement = true

        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: Self, _) in
            self.background.layer.borderColor = self.chipColor?.resolvedColor(with: self.traitCollection).cgColor
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(with chip: AssignViewModel.PersonChip) {
        avatar.configure(initials: chip.initials, color: chip.color)
        nameLabel.text = chip.name
        amountLabel.text = chip.amount

        let color = chip.color.uiColor
        let selectionChanged = isChipSelected != chip.isSelected && chipColor != nil
        isChipSelected = chip.isSelected
        let applySelection = {
            self.background.backgroundColor = chip.isSelected
                ? color.withAlphaComponent(0.18)
                : .secondarySystemGroupedBackground
            self.background.layer.borderWidth = chip.isSelected ? 2 : 0
        }
        // A short cross-fade when the selection moves between people, so the eye follows
        // it; instant with Reduce Motion or on first display.
        if selectionChanged, window != nil, !UIAccessibility.isReduceMotionEnabled {
            UIView.transition(with: background, duration: 0.2, options: [.transitionCrossDissolve, .allowUserInteraction], animations: applySelection)
        } else {
            applySelection()
        }
        // Border colors are CGColors, which don't follow dark mode on their own; resolve
        // against this cell's traits (and again on a mode change, below).
        background.layer.borderColor = color.resolvedColor(with: traitCollection).cgColor

        accessibilityLabel = chip.name
        accessibilityValue = String(localized: "\(chip.amount) so far")
        accessibilityTraits = chip.isSelected ? [.button, .selected] : .button
        accessibilityHint = chip.isSelected ? nil : String(localized: "Selects this person, then tap the items they had.")
        self.chipColor = color
    }

    private var chipColor: UIColor?
    private var isChipSelected = false
}
