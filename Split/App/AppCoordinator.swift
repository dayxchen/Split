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

    init(window: UIWindow, dependencies: AppDependencies) {
        self.window = window
        self.dependencies = dependencies
        self.navigationController = UINavigationController()
        navigationController.navigationBar.prefersLargeTitles = true
    }

    func start() {
        let history = HistoryViewController()
        history.onNewSplit = { [weak self] in self?.startNewSplit() }
        navigationController.viewControllers = [history]

        window.rootViewController = navigationController
        window.makeKeyAndVisible()

        #if DEBUG
        openDemoScreenIfRequested()
        #endif
    }

    // MARK: - New split flow

    private func startNewSplit() {
        let bill = Bill(title: String(localized: "New Split"))
        showReview(for: BillDraft(bill: bill), receiptSubtotal: nil)
    }

    private func startSplit(from receipt: ParsedReceipt) {
        let bill = receipt.makeBill(title: String(localized: "New Split"))
        showReview(for: BillDraft(bill: bill), receiptSubtotal: receipt.subtotal)
    }

    private func showReview(for draft: BillDraft, receiptSubtotal: Decimal?) {
        self.draft = draft
        let viewModel = ReviewViewModel(
            draft: draft,
            receiptSubtotal: receiptSubtotal,
            formatter: dependencies.moneyFormatter
        )
        let review = ReviewViewController(viewModel: viewModel)
        navigationController.pushViewController(review, animated: true)
    }
}

#if DEBUG
extension AppCoordinator {
    fileprivate func openDemoScreenIfRequested() {
        switch DemoLaunch.requestedScreen {
        case .review:
            startSplit(from: DemoLaunch.sampleReceipt(using: dependencies.parser))
        case nil:
            break
        }
    }
}
#endif
