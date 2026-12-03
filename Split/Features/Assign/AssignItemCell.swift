import UIKit

/// An item on the Assign screen: who has it (badge), name, who shares it, price, and a
/// checkmark when the selected person is on it.
final class AssignItemCell: UICollectionViewListCell {
    private let badge = AssigneeBadgeView()

    func configure(with row: AssignViewModel.ItemRow, selectedColor: UIColor?) {
        badge.assignees = row.assignees

        var content = UIListContentConfiguration.subtitleCell()
        content.text = row.name
        content.secondaryText = row.detail
        content.secondaryTextProperties.color = row.isAssigned ? .secondaryLabel : .warningText
        content.textToSecondaryTextVerticalPadding = 2
        contentConfiguration = content

        accessories = [
            .customView(configuration: .init(customView: badge, placement: .leading(), reservedLayoutWidth: .actual)),
            .label(text: row.price, options: .init(font: .monospacedDigits(forTextStyle: .body), adjustsFontForContentSizeCategory: true)),
            // Hidden rather than removed, so the price doesn't shift sideways on each tap.
            .checkmark(
                displayed: .always,
                options: .init(isHidden: !row.includesSelectedPerson, reservedLayoutWidth: .standard, tintColor: selectedColor)
            ),
        ]

        accessibilityLabel = row.accessibilityLabel
        accessibilityHint = row.accessibilityHint
        accessibilityTraits = row.includesSelectedPerson ? [.button, .selected] : .button
    }
}
