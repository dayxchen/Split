import UIKit
import SplitKit

/// Owns navigation. View controllers report what the user did through closures; the
/// coordinator decides what comes next. No view controller knows which screen follows it,
/// so the flow can be reordered without touching the screens themselves.
@MainActor
final class AppCoordinator {
    private let window: UIWindow
    private let dependencies: AppDependencies
    private let navigationController: UINavigationController

    /// The bill being edited in the current new-split flow, shared by its screens.
    private var draft: BillDraft?
    private lazy var scanFlow = makeScanFlow()

    init(window: UIWindow, dependencies: AppDependencies) {
        self.window = window
        self.dependencies = dependencies
        self.navigationController = UINavigationController()
        navigationController.navigationBar.prefersLargeTitles = true
    }

    func start() {
        let history = HistoryViewController()
        history.onNewSplit = { [weak self] method in
            switch method {
            case .scan: self?.scanFlow.start(from: .camera)
            case .photo: self?.scanFlow.start(from: .photoLibrary)
            case .manual: self?.startNewSplit()
            }
        }
        navigationController.viewControllers = [history]

        window.rootViewController = navigationController
        window.makeKeyAndVisible()

        #if DEBUG
        openDemoScreenIfRequested()
        #endif
    }

    // MARK: - New split flow

    private func makeScanFlow() -> ScanFlow {
        let flow = ScanFlow(
            navigationController: navigationController,
            recognizer: dependencies.textRecognizer,
            parser: dependencies.parser,
            cameraAuthorization: dependencies.cameraAuthorization
        )
        flow.onReceipt = { [weak self] in self?.startSplit(from: $0) }
        flow.onEnterManually = { [weak self] in self?.startNewSplit() }
        return flow
    }

    private func startNewSplit() {
        let bill = Bill(title: String(localized: "New Split"))
        showReview(for: BillDraft(bill: bill), receiptSubtotal: nil)
    }

    private func startSplit(from receipt: ParsedReceipt, animated: Bool = true) {
        let bill = receipt.makeBill(title: String(localized: "New Split"))
        showReview(for: BillDraft(bill: bill), receiptSubtotal: receipt.subtotal, animated: animated)
    }

    private func showReview(for draft: BillDraft, receiptSubtotal: Decimal?, animated: Bool = true) {
        self.draft = draft
        let viewModel = ReviewViewModel(
            draft: draft,
            receiptSubtotal: receiptSubtotal,
            formatter: dependencies.moneyFormatter
        )
        viewModel.onContinue = { [weak self] in self?.showPeople() }
        let review = ReviewViewController(viewModel: viewModel)

        // Review takes the place of the "Reading receipt" screen, so Back goes home rather
        // than to a finished spinner.
        var stack = navigationController.viewControllers
        if stack.last is ScanViewController {
            stack.removeLast()
        }
        navigationController.setViewControllers(stack + [review], animated: animated)
    }

    private func showPeople(animated: Bool = true) {
        guard let draft else { return }
        let viewModel = PeopleViewModel(draft: draft)
        viewModel.onContinue = { [weak self] in self?.showAssign() }
        navigationController.pushViewController(PeopleViewController(viewModel: viewModel), animated: animated)
    }

    private func showAssign(animated: Bool = true) {
        guard let draft else { return }
        let viewModel = AssignViewModel(
            draft: draft,
            calculator: dependencies.calculator,
            formatter: dependencies.moneyFormatter
        )
        viewModel.onContinue = { [weak self] in self?.showSummary() }
        navigationController.pushViewController(AssignViewController(viewModel: viewModel), animated: animated)
    }

    private func showSummary(animated: Bool = true) {
        guard let draft else { return }
        let viewModel = SummaryViewModel(
            draft: draft,
            calculator: dependencies.calculator,
            formatter: dependencies.moneyFormatter
        )
        viewModel.onDone = { [weak self] in self?.finishSplit() }
        navigationController.pushViewController(SummaryViewController(viewModel: viewModel), animated: animated)
    }

    /// Ends the flow and returns home. Saving to history is added with persistence.
    private func finishSplit() {
        draft = nil
        navigationController.popToRootViewController(animated: true)
    }
}

#if DEBUG
extension AppCoordinator {
    fileprivate func openDemoScreenIfRequested() {
        guard let screen = DemoLaunch.requestedScreen else { return }
        let receipt = DemoLaunch.sampleReceipt(using: dependencies.parser)
        startSplit(from: receipt, animated: false)
        guard screen != .review, let draft else { return }

        draft.update { DemoLaunch.addSamplePeople(to: &$0, assignment: screen == .people ? .none : screen == .assign ? .partial : .complete) }
        showPeople(animated: false)
        guard screen != .people else { return }
        showAssign(animated: false)
        if screen == .summary {
            showSummary(animated: false)
        }
    }
}
#endif
