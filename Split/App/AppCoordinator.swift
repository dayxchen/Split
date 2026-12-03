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

    /// The bill being edited in the current split flow, shared by its screens.
    private var draft: BillDraft?
    private lazy var scanFlow = makeScanFlow()

    init(window: UIWindow, dependencies: AppDependencies) {
        self.window = window
        self.dependencies = dependencies
        self.navigationController = UINavigationController()
        navigationController.navigationBar.prefersLargeTitles = true
    }

    func start() {
        navigationController.viewControllers = [makeHistory()]
        window.rootViewController = navigationController
        window.makeKeyAndVisible()

        #if DEBUG
        openDemoScreenIfRequested()
        #endif
    }

    // MARK: - Starting a split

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
        let review = makeReview(draft: draft, receiptSubtotal: receiptSubtotal)

        // Review takes the place of the "Reading receipt" screen, so Back goes home rather
        // than to a finished spinner.
        var stack = navigationController.viewControllers
        if stack.last is ScanViewController {
            stack.removeLast()
        }
        navigationController.setViewControllers(stack + [review], animated: true)
    }

    /// Opens a saved split on its summary, with Review, People and Assign underneath, so
    /// Back walks through the steps to change anything.
    private func reopen(_ bill: Bill) {
        let draft = BillDraft(bill: bill)
        self.draft = draft
        navigationController.setViewControllers(
            [navigationController.viewControllers[0]] + makeFlowScreens(for: draft, upTo: .summary),
            animated: true
        )
    }

    // MARK: - Finishing

    /// Saves the split, then returns home, where History reloads and shows it.
    private func finishSplit() {
        guard let draft else { return }
        Task {
            do {
                try await dependencies.repository.save(draft.bill)
                Haptics.success()
                self.draft = nil
                navigationController.popToRootViewController(animated: true)
            } catch {
                Haptics.warning()
                showSaveFailedAlert()
            }
        }
    }

    private func showSaveFailedAlert() {
        let alert = UIAlertController(
            title: String(localized: "Couldn't save this split"),
            message: String(localized: "Your split is still here. Try again, or close it without saving."),
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: String(localized: "Close Without Saving"), style: .destructive) { [weak self] _ in
            self?.draft = nil
            self?.navigationController.popToRootViewController(animated: true)
        })
        alert.addAction(UIAlertAction(title: String(localized: "Try Again"), style: .default) { [weak self] _ in
            self?.finishSplit()
        })
        navigationController.present(alert, animated: true)
    }

    // MARK: - Screens

    private enum Step: Int, Comparable {
        case review, people, assign, summary

        static func < (lhs: Step, rhs: Step) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    /// Review through `last`, in order, all sharing `draft`.
    private func makeFlowScreens(for draft: BillDraft, upTo last: Step) -> [UIViewController] {
        var screens: [UIViewController] = [makeReview(draft: draft, receiptSubtotal: nil)]
        if last >= .people { screens.append(makePeople(draft: draft)) }
        if last >= .assign { screens.append(makeAssign(draft: draft)) }
        if last >= .summary { screens.append(makeSummary(draft: draft)) }
        return screens
    }

    private func makeHistory() -> UIViewController {
        let viewModel = HistoryViewModel(repository: dependencies.repository, formatter: dependencies.moneyFormatter)
        viewModel.onNewSplit = { [weak self] method in
            switch method {
            case .scan: self?.scanFlow.start(from: .camera)
            case .photo: self?.scanFlow.start(from: .photoLibrary)
            case .manual: self?.startNewSplit()
            }
        }
        viewModel.onOpen = { [weak self] in self?.reopen($0) }
        return HistoryViewController(viewModel: viewModel)
    }

    private func makeReview(draft: BillDraft, receiptSubtotal: Decimal?) -> UIViewController {
        let viewModel = ReviewViewModel(draft: draft, receiptSubtotal: receiptSubtotal, formatter: dependencies.moneyFormatter)
        viewModel.onContinue = { [weak self] in self?.push(.people, for: draft) }
        return ReviewViewController(viewModel: viewModel)
    }

    private func makePeople(draft: BillDraft) -> UIViewController {
        let viewModel = PeopleViewModel(draft: draft)
        viewModel.onContinue = { [weak self] in self?.push(.assign, for: draft) }
        return PeopleViewController(viewModel: viewModel)
    }

    private func makeAssign(draft: BillDraft) -> UIViewController {
        let viewModel = AssignViewModel(draft: draft, calculator: dependencies.calculator, formatter: dependencies.moneyFormatter)
        viewModel.onContinue = { [weak self] in self?.push(.summary, for: draft) }
        return AssignViewController(viewModel: viewModel)
    }

    private func makeSummary(draft: BillDraft) -> UIViewController {
        let viewModel = SummaryViewModel(draft: draft, calculator: dependencies.calculator, formatter: dependencies.moneyFormatter)
        viewModel.onDone = { [weak self] in self?.finishSplit() }
        return SummaryViewController(viewModel: viewModel)
    }

    private func push(_ step: Step, for draft: BillDraft) {
        let screen: UIViewController = switch step {
        case .review: makeReview(draft: draft, receiptSubtotal: nil)
        case .people: makePeople(draft: draft)
        case .assign: makeAssign(draft: draft)
        case .summary: makeSummary(draft: draft)
        }
        navigationController.pushViewController(screen, animated: true)
    }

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
}

#if DEBUG
extension AppCoordinator {
    fileprivate func openDemoScreenIfRequested() {
        guard let screen = DemoLaunch.requestedScreen else { return }
        let parser = dependencies.parser

        if screen == .history {
            let repository = dependencies.repository
            Task {
                for bill in DemoLaunch.sampleHistory(using: parser) {
                    try? await repository.save(bill)
                }
                // The list loaded before the samples were saved; a fresh root reloads it.
                navigationController.setViewControllers([makeHistory()], animated: false)
            }
            return
        }

        var bill = DemoLaunch.sampleReceipt(using: parser).makeBill(title: "The Corner Diner")
        let last: Step = switch screen {
        case .review: .review
        case .people: .people
        case .assign: .assign
        case .summary, .history: .summary
        }
        if last >= .people {
            DemoLaunch.addSamplePeople(to: &bill, assignment: last == .people ? .none : last == .assign ? .partial : .complete)
        }
        let draft = BillDraft(bill: bill)
        self.draft = draft
        navigationController.setViewControllers(
            [navigationController.viewControllers[0]] + makeFlowScreens(for: draft, upTo: last),
            animated: false
        )
    }
}
#endif
