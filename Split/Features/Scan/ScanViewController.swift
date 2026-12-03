import Combine
import UIKit

/// Shown while a receipt is being read, and in place of Review when reading fails.
/// The whole screen is a `UIContentUnavailableConfiguration`: a spinner while reading,
/// then an explanation with "Try Again" and "Enter by Hand".
final class ScanViewController: UIViewController {
    private let viewModel: ScanViewModel
    private var state: ScanViewModel.State = .idle
    private var cancellables = Set<AnyCancellable>()

    init(viewModel: ScanViewModel) {
        self.viewModel = viewModel
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = String(localized: "Scan")
        view.backgroundColor = .systemGroupedBackground
        navigationItem.largeTitleDisplayMode = .never

        viewModel.$state
            .removeDuplicates()
            .sink { [weak self] state in
                guard let self else { return }
                self.state = state
                setNeedsUpdateContentUnavailableConfiguration()
                announce(state)
            }
            .store(in: &cancellables)
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        // Going back stops the read: no point finishing work nobody will see.
        if isMovingFromParent {
            viewModel.cancel()
        }
    }

    override func updateContentUnavailableConfiguration(using configurationState: UIContentUnavailableConfigurationState) {
        switch state {
        case .idle:
            contentUnavailableConfiguration = nil

        case .reading(let pageCount):
            var configuration = UIContentUnavailableConfiguration.loading()
            configuration.text = String(localized: "Reading receipt…")
            configuration.secondaryText = pageCount > 1
                ? String(localized: "\(pageCount) pages. This takes a few seconds.")
                : String(localized: "This takes a few seconds.")
            contentUnavailableConfiguration = configuration

        case .failed(let failure):
            var configuration = UIContentUnavailableConfiguration.empty()
            configuration.image = UIImage(systemName: failure == .noItems ? "doc.text.magnifyingglass" : "camera.metering.unknown")
            configuration.text = failure.title
            configuration.secondaryText = failure.message

            var retry = UIButton.Configuration.filled()
            retry.title = String(localized: "Try Again")
            retry.cornerStyle = .capsule
            configuration.button = retry
            configuration.buttonProperties.primaryAction = UIAction { [weak self] _ in self?.viewModel.retryTapped() }

            var manual = UIButton.Configuration.plain()
            manual.title = String(localized: "Enter Items by Hand")
            configuration.secondaryButton = manual
            configuration.secondaryButtonProperties.primaryAction = UIAction { [weak self] _ in
                self?.viewModel.enterManuallyTapped()
            }
            contentUnavailableConfiguration = configuration
        }
    }

    /// VoiceOver users can't see the spinner change into an error, so say it; a failure
    /// also gets a warning haptic, felt even with the phone held away from the receipt.
    private func announce(_ state: ScanViewModel.State) {
        switch state {
        case .reading:
            UIAccessibility.post(notification: .announcement, argument: String(localized: "Reading receipt"))
        case .failed(let failure):
            Haptics.warning()
            UIAccessibility.post(notification: .screenChanged, argument: "\(failure.title). \(failure.message)")
        case .idle:
            break
        }
    }
}
