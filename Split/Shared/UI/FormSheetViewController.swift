import UIKit

/// Base class for the small edit sheets (item, tax, tip): a scrolling stack of fields with
/// Cancel and Save buttons, kept above the keyboard.
///
/// Subclasses add their fields to `stackView`, override `save()`, and call
/// `setSaveEnabled(_:)` as their form becomes valid or invalid.
class FormSheetViewController: UIViewController {
    let stackView = UIStackView()
    private let scrollView = UIScrollView()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground

        navigationItem.leftBarButtonItem = UIBarButtonItem(
            systemItem: .cancel,
            primaryAction: UIAction { [weak self] _ in self?.dismiss(animated: true) }
        )
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            systemItem: .save,
            primaryAction: UIAction { [weak self] _ in self?.saveAndDismiss() }
        )

        scrollView.alwaysBounceVertical = true
        scrollView.keyboardDismissMode = .interactive
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        stackView.axis = .vertical
        stackView.spacing = 20
        stackView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stackView)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            // The keyboard layout guide moves with the keyboard, so fields are never hidden.
            scrollView.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),

            stackView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 20),
            stackView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -20),
            stackView.leadingAnchor.constraint(equalTo: view.readableContentGuide.leadingAnchor),
            stackView.trailingAnchor.constraint(equalTo: view.readableContentGuide.trailingAnchor),
            // Vertical scrolling only.
            scrollView.contentLayoutGuide.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
        ])
    }

    func setSaveEnabled(_ isEnabled: Bool) {
        navigationItem.rightBarButtonItem?.isEnabled = isEnabled
    }

    /// Called when Save is tapped. Subclasses commit their changes here.
    func save() {}

    /// Lets the Return key on the last field save the form.
    func saveAndDismiss() {
        guard navigationItem.rightBarButtonItem?.isEnabled ?? false else { return }
        save()
        dismiss(animated: true)
    }
}

extension UIViewController {
    /// Presents a form in a sheet with its own navigation bar. It opens at half height, or
    /// full height at accessibility text sizes where half wouldn't fit.
    func presentFormSheet(_ form: UIViewController) {
        let navigation = UINavigationController(rootViewController: form)
        if let sheet = navigation.sheetPresentationController {
            let isLargeText = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
            sheet.detents = isLargeText ? [.large()] : [.medium(), .large()]
            sheet.prefersGrabberVisible = true
        }
        present(navigation, animated: true)
    }
}
