import Combine
import UIKit

/// The home screen: saved splits grouped by month, and the ways to start a new one.
final class HistoryViewController: UIViewController {
    private let viewModel: HistoryViewModel
    private var sections: [HistoryViewModel.Section] = []
    private var cancellables = Set<AnyCancellable>()

    private lazy var collectionView = UICollectionView(frame: .zero, collectionViewLayout: makeLayout())
    private var dataSource: UICollectionViewDiffableDataSource<String, UUID>!

    init(viewModel: HistoryViewModel) {
        self.viewModel = viewModel
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        title = String(localized: "Split")
        view.backgroundColor = .systemGroupedBackground

        let newSplit = UIBarButtonItem(image: UIImage(systemName: "plus"), menu: makeNewSplitMenu())
        newSplit.accessibilityLabel = String(localized: "New split")
        navigationItem.rightBarButtonItem = newSplit

        configureHierarchy()
        configureDataSource()

        viewModel.$content
            .sink { [weak self] in self?.render($0) }
            .store(in: &cancellables)
        viewModel.$alertMessage
            .compactMap { $0 }
            .sink { [weak self] in self?.presentAlert($0) }
            .store(in: &cancellables)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // Picks up a split saved or changed in the flow just closed.
        Task { await viewModel.reload() }
    }

    // MARK: - Rendering

    private func render(_ content: HistoryViewModel.Content) {
        let oldRows = Dictionary(uniqueKeysWithValues: sections.flatMap(\.rows).map { ($0.id, $0) })
        if case .loaded(let newSections) = content {
            sections = newSections
        } else {
            sections = []
        }
        collectionView.isHidden = sections.isEmpty
        setNeedsUpdateContentUnavailableConfiguration()

        var snapshot = NSDiffableDataSourceSnapshot<String, UUID>()
        for section in sections {
            snapshot.appendSections([section.id])
            snapshot.appendItems(section.rows.map(\.id), toSection: section.id)
        }
        // A reopened and edited split keeps its ID but may have a new title or total.
        let changed = sections.flatMap(\.rows).filter { oldRows[$0.id] != nil && oldRows[$0.id] != $0 }
        snapshot.reconfigureItems(changed.map(\.id))
        dataSource.apply(snapshot, animatingDifferences: view.window != nil)
    }

    override func updateContentUnavailableConfiguration(using state: UIContentUnavailableConfigurationState) {
        switch viewModel.content {
        case .loaded:
            contentUnavailableConfiguration = nil
        case .loading:
            contentUnavailableConfiguration = UIContentUnavailableConfiguration.loading()
        case .empty:
            contentUnavailableConfiguration = makeEmptyConfiguration()
        case .failed(let message):
            var configuration = UIContentUnavailableConfiguration.empty()
            configuration.image = UIImage(systemName: "exclamationmark.triangle")
            configuration.text = String(localized: "Couldn't load your splits")
            configuration.secondaryText = message
            var retry = UIButton.Configuration.filled()
            retry.title = String(localized: "Try Again")
            retry.cornerStyle = .capsule
            configuration.button = retry
            configuration.buttonProperties.primaryAction = UIAction { [weak self] _ in
                Task { await self?.viewModel.reload() }
            }
            contentUnavailableConfiguration = configuration
        }
    }

    private func makeEmptyConfiguration() -> UIContentUnavailableConfiguration {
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
        configuration.buttonProperties.primaryAction = UIAction { [weak self] _ in self?.viewModel.newSplit(.scan) }

        var other = UIButton.Configuration.plain()
        other.title = String(localized: "Other Ways to Start")
        configuration.secondaryButton = other
        configuration.secondaryButtonProperties.menu = UIMenu(children: [photoAction, manualAction])
        return configuration
    }

    // MARK: - Collection view

    private func configureHierarchy() {
        collectionView.backgroundColor = .clear
        collectionView.delegate = self
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(collectionView)
        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: view.topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    private func makeLayout() -> UICollectionViewLayout {
        var configuration = UICollectionLayoutListConfiguration(appearance: .insetGrouped)
        configuration.headerMode = .supplementary
        configuration.trailingSwipeActionsConfigurationProvider = { [weak self] indexPath in
            guard let self, let id = dataSource.itemIdentifier(for: indexPath) else { return nil }
            let delete = UIContextualAction(style: .destructive, title: String(localized: "Delete")) { [weak self] _, _, completion in
                Task { await self?.viewModel.delete(id: id) }
                completion(true)
            }
            delete.image = UIImage(systemName: "trash")
            return UISwipeActionsConfiguration(actions: [delete])
        }
        return UICollectionViewCompositionalLayout.list(using: configuration)
    }

    private func configureDataSource() {
        let cell = UICollectionView.CellRegistration<UICollectionViewListCell, UUID> { [weak self] cell, _, id in
            guard let row = self?.sections.lazy.flatMap(\.rows).first(where: { $0.id == id }) else { return }
            cell.configurationUpdateHandler = { cell, state in
                guard let cell = cell as? UICollectionViewListCell else { return }
                let isStacked = state.prefersStackedLayout
                var content = UIListContentConfiguration.subtitleCell()
                content.text = row.title
                content.textProperties.font = .preferredFont(forTextStyle: .headline)
                content.secondaryText = isStacked ? "\(row.total)\n\(row.detail)" : row.detail
                content.secondaryTextProperties.color = .secondaryLabel
                content.textToSecondaryTextVerticalPadding = 3
                cell.contentConfiguration = content

                var accessories: [UICellAccessory] = [.disclosureIndicator()]
                if !isStacked {
                    accessories.insert(.label(text: row.total, options: .init(
                        tintColor: .label,
                        font: .monospacedDigits(forTextStyle: .body, weight: .semibold),
                        adjustsFontForContentSizeCategory: true
                    )), at: 0)
                }
                cell.accessories = accessories
            }
            cell.accessibilityLabel = row.accessibilityLabel
            cell.accessibilityHint = String(localized: "Opens the split.")
        }

        dataSource = UICollectionViewDiffableDataSource(collectionView: collectionView) { collectionView, indexPath, id in
            collectionView.dequeueConfiguredReusableCell(using: cell, for: indexPath, item: id)
        }

        let header = UICollectionView.SupplementaryRegistration<UICollectionViewListCell>(
            elementKind: UICollectionView.elementKindSectionHeader
        ) { [weak self] header, _, indexPath in
            var content = UIListContentConfiguration.groupedHeader()
            content.text = self?.sections[safe: indexPath.section]?.title
            header.contentConfiguration = content
        }
        dataSource.supplementaryViewProvider = { collectionView, _, indexPath in
            collectionView.dequeueConfiguredReusableSupplementary(using: header, for: indexPath)
        }
    }

    // MARK: - Menus and alerts

    private func makeNewSplitMenu() -> UIMenu {
        let scan = UIAction(title: String(localized: "Scan Receipt"), image: UIImage(systemName: "doc.viewfinder")) { [weak self] _ in
            self?.viewModel.newSplit(.scan)
        }
        return UIMenu(children: [scan, photoAction, manualAction])
    }

    private var photoAction: UIAction {
        UIAction(title: String(localized: "Choose Photo"), image: UIImage(systemName: "photo")) { [weak self] _ in
            self?.viewModel.newSplit(.photo)
        }
    }

    private var manualAction: UIAction {
        UIAction(title: String(localized: "Enter Items by Hand"), image: UIImage(systemName: "keyboard")) { [weak self] _ in
            self?.viewModel.newSplit(.manual)
        }
    }

    private func presentAlert(_ message: String) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: String(localized: "OK"), style: .default) { [weak self] _ in
            self?.viewModel.alertDismissed()
        })
        present(alert, animated: true)
    }
}

// MARK: - UICollectionViewDelegate

extension HistoryViewController: UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: true)
        guard let id = dataSource.itemIdentifier(for: indexPath) else { return }
        Task { await viewModel.open(id: id) }
    }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
