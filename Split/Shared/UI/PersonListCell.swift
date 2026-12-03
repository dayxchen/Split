import SplitKit
import UIKit

/// A list cell with a person's avatar in front of its content.
///
/// The avatar lives in the cell, not in the configuration closure, so a reused cell
/// recolors its existing avatar instead of building a new view on every reconfigure.
final class PersonListCell: UICollectionViewListCell {
    let avatar = PersonAvatarView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        accessories = [avatarAccessory]
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Put this first when replacing the cell's accessories, to keep the avatar.
    var avatarAccessory: UICellAccessory {
        .customView(configuration: .init(customView: avatar, placement: .leading(), reservedLayoutWidth: .actual))
    }
}
