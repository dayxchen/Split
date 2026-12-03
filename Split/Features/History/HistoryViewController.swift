import UIKit

/// The home screen. For now it only shows the empty state and starts a new split; the list
/// of saved splits arrives with persistence.
final class HistoryViewController: UIViewController {
    var onNewSplit: (() -> Void)?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = String(localized: "Split")
        view.backgroundColor = .systemGroupedBackground

        let newSplit = UIBarButtonItem(
            systemItem: .add,
            primaryAction: UIAction { [weak self] _ in self?.onNewSplit?() }
        )
        newSplit.accessibilityLabel = String(localized: "New split")
        navigationItem.rightBarButtonItem = newSplit
    }

    override func updateContentUnavailableConfiguration(using state: UIContentUnavailableConfigurationState) {
        var configuration = UIContentUnavailableConfiguration.empty()
        configuration.image = UIImage(systemName: "receipt")
        configuration.text = String(localized: "No splits yet")
        configuration.secondaryText = String(localized: "Scan a receipt or enter items by hand to split a bill with friends.")
        var button = UIButton.Configuration.filled()
        button.title = String(localized: "New Split")
        button.cornerStyle = .capsule
        configuration.button = button
        configuration.buttonProperties.primaryAction = UIAction { [weak self] _ in self?.onNewSplit?() }
        contentUnavailableConfiguration = configuration
    }
}
