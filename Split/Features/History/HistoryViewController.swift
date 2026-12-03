import UIKit

/// The home screen. For now it shows the empty state and starts a new split; the list of
/// saved splits arrives with persistence.
final class HistoryViewController: UIViewController {
    /// How the user wants to enter the receipt.
    enum NewSplitMethod {
        case scan
        case photo
        case manual
    }

    var onNewSplit: ((NewSplitMethod) -> Void)?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = String(localized: "Split")
        view.backgroundColor = .systemGroupedBackground

        let newSplit = UIBarButtonItem(image: UIImage(systemName: "plus"), menu: makeNewSplitMenu())
        newSplit.accessibilityLabel = String(localized: "New split")
        navigationItem.rightBarButtonItem = newSplit
    }

    override func updateContentUnavailableConfiguration(using state: UIContentUnavailableConfigurationState) {
        var configuration = UIContentUnavailableConfiguration.empty()
        configuration.image = UIImage(systemName: "receipt")
        configuration.text = String(localized: "No splits yet")
        configuration.secondaryText = String(localized: "Scan a receipt to split the bill with friends. Tax and tip are shared fairly, to the cent.")

        var scan = UIButton.Configuration.filled()
        scan.title = String(localized: "Scan Receipt")
        scan.image = UIImage(systemName: "doc.viewfinder")
        scan.imagePadding = 6
        scan.cornerStyle = .capsule
        configuration.button = scan
        configuration.buttonProperties.primaryAction = UIAction { [weak self] _ in self?.onNewSplit?(.scan) }

        var other = UIButton.Configuration.plain()
        other.title = String(localized: "Other Ways to Start")
        configuration.secondaryButton = other
        configuration.secondaryButtonProperties.menu = UIMenu(children: [photoAction, manualAction])
        contentUnavailableConfiguration = configuration
    }

    // MARK: - Menu

    private func makeNewSplitMenu() -> UIMenu {
        let scan = UIAction(title: String(localized: "Scan Receipt"), image: UIImage(systemName: "doc.viewfinder")) { [weak self] _ in
            self?.onNewSplit?(.scan)
        }
        return UIMenu(children: [scan, photoAction, manualAction])
    }

    private var photoAction: UIAction {
        UIAction(title: String(localized: "Choose Photo"), image: UIImage(systemName: "photo")) { [weak self] _ in
            self?.onNewSplit?(.photo)
        }
    }

    private var manualAction: UIAction {
        UIAction(title: String(localized: "Enter Items by Hand"), image: UIImage(systemName: "keyboard")) { [weak self] _ in
            self?.onNewSplit?(.manual)
        }
    }
}
