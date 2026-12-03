import UIKit

/// The app's few haptics, in one place so they stay consistent and sparing.
///
/// Used only where a tap changes something the user can't fully see under their finger:
/// - **selection**: assigning an item, or picking a person to assign to.
/// - **light**: a person or item added.
/// - **success / warning**: a split saved, or a receipt that couldn't be read.
///
/// iOS skips these on its own when System Haptics is off in Settings.
@MainActor
enum Haptics {
    private static let selectionGenerator = UISelectionFeedbackGenerator()
    private static let lightGenerator = UIImpactFeedbackGenerator(style: .light)
    private static let notificationGenerator = UINotificationFeedbackGenerator()

    static func selection() {
        selectionGenerator.selectionChanged()
        // Readies the Taptic Engine for the next tap, which usually comes right after.
        selectionGenerator.prepare()
    }

    static func light() {
        lightGenerator.impactOccurred()
    }

    static func success() {
        notificationGenerator.notificationOccurred(.success)
    }

    static func warning() {
        notificationGenerator.notificationOccurred(.warning)
    }
}
