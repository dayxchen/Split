import UIKit

/// An item on the Assign screen: who has it (badge), name, who shares it, price, and a
/// checkmark when the selected person is on it.
final class AssignItemCell: UICollectionViewListCell {
    private let badge = AssigneeBadgeView()
    private var row: AssignViewModel.ItemRow?
    private var selectedColor: UIColor?

    func configure(with row: AssignViewModel.ItemRow, selectedColor: UIColor?) {
        // The same item with different people: the badge just changed under the user's
        // finger, so give it a small pop. A reused cell showing another item doesn't.
        let assigneesChanged = self.row?.id == row.id && self.row?.assignees != row.assignees
        self.row = row
        self.selectedColor = selectedColor
        badge.assignees = row.assignees
        if assigneesChanged {
            badge.pop()
        }

        accessibilityLabel = row.accessibilityLabel
        accessibilityHint = row.accessibilityHint
        accessibilityTraits = row.includesSelectedPerson ? [.button, .selected] : .button
        setNeedsUpdateConfiguration()
    }

    /// Runs on every state change, including a text size change, so the layout below
    /// switches as soon as the user changes their setting.
    override func updateConfiguration(using state: UICellConfigurationState) {
        super.updateConfiguration(using: state)
        guard let row else { return }
        let isStacked = state.traitCollection.preferredContentSizeCategory.isAccessibilityCategory

        var content = UIListContentConfiguration.subtitleCell().updated(for: state)
        content.text = row.name
        // At accessibility sizes, a price beside the name would squeeze it into a sliver,
        // so the price moves onto its own line.
        content.secondaryText = isStacked ? "\(row.detail)\n\(row.price)" : row.detail
        content.secondaryTextProperties.color = row.isAssigned ? .secondaryLabel : .warningText
        content.textToSecondaryTextVerticalPadding = 2
        contentConfiguration = content

        var accessories: [UICellAccessory] = [
            .customView(configuration: .init(customView: badge, placement: .leading(), reservedLayoutWidth: .actual)),
        ]
        if !isStacked {
            accessories.append(.label(text: row.price, options: .init(
                font: .monospacedDigits(forTextStyle: .body),
                adjustsFontForContentSizeCategory: true
            )))
        }
        // Hidden rather than removed, so the price doesn't shift sideways on each tap.
        accessories.append(.checkmark(
            displayed: .always,
            options: .init(isHidden: !row.includesSelectedPerson, reservedLayoutWidth: .standard, tintColor: selectedColor)
        ))
        self.accessories = accessories
    }
}
