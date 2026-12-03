import Combine
import SplitKit
import UIKit

/// Shows the receipt's items with tax, tip and totals, and lets the user fix anything the
/// scan got wrong. Rendering only: every decision is made in `ReviewViewModel`.
final class ReviewViewController: UIViewController {
    private enum Section: Hashable {
        case warning
        case items
        case totals
    }

    /// Rows are identified by ID only; their contents are read from `state` when a cell is
    /// configured. Editing an item's price then keeps the same identifier and is applied as
    /// a reconfigure, instead of a delete plus insert that would flash the row.
    private enum Row: Hashable {
        case warning
        case item(LineItem.ID)
        case addItem
        case subtotal
        case tax
        case tip
        case total
    }

    private let viewModel: ReviewViewModel
    private var state: ReviewViewModel.State
    private var cancellables = Set<AnyCancellable>()

    private lazy var collectionView = UICollectionView(frame: .zero, collectionViewLayout: makeLayout())
    private var dataSource: UICollectionViewDiffableDataSource<Section, Row>!
    private let actionBar = PrimaryActionBar()

    init(viewModel: ReviewViewModel) {
        self.viewModel = viewModel
        self.state = viewModel.state
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground
        navigationItem.largeTitleDisplayMode = .never

        let rename = UIBarButtonItem(
            image: UIImage(systemName: "pencil"),
            primaryAction: UIAction { [weak self] _ in self?.presentRename() }
        )
        rename.accessibilityLabel = String(localized: "Rename split")
        navigationItem.rightBarButtonItem = rename

        configureHierarchy()
        configureDataSource()

        actionBar.onTap = { [weak self] in self?.viewModel.continueTapped() }

        viewModel.$state
            .sink { [weak self] in self?.render($0) }
            .store(in: &cancellables)
    }

    override func updateContentUnavailableConfiguration(using configurationState: UIContentUnavailableConfigurationState) {
        guard state.items.isEmpty else {
            contentUnavailableConfiguration = nil
            return
        }
        var configuration = UIContentUnavailableConfiguration.empty()
        configuration.image = UIImage(systemName: "list.bullet.rectangle")
        configuration.text = String(localized: "No items yet")
        configuration.secondaryText = String(localized: "Add each item from the receipt with its price.")
        var button = UIButton.Configuration.filled()
        button.title = String(localized: "Add Item")
        button.image = UIImage(systemName: "plus")
        button.imagePadding = 6
        button.cornerStyle = .capsule
        configuration.button = button
        configuration.buttonProperties.primaryAction = UIAction { [weak self] _ in self?.presentItemEditor(for: nil) }
        contentUnavailableConfiguration = configuration
    }

    // MARK: - Rendering

    private func render(_ newState: ReviewViewModel.State) {
        let oldState = state
        state = newState

        title = newState.title
        actionBar.update(
            title: String(localized: "Add People"),
            subtitle: newState.continueSubtitle,
            isEnabled: newState.canContinue
        )
        collectionView.isHidden = newState.items.isEmpty
        actionBar.isHidden = newState.items.isEmpty
        setNeedsUpdateContentUnavailableConfiguration()

        var snapshot = NSDiffableDataSourceSnapshot<Section, Row>()
        if newState.warning != nil {
            snapshot.appendSections([.warning])
            snapshot.appendItems([.warning], toSection: .warning)
        }
        snapshot.appendSections([.items, .totals])
        snapshot.appendItems(newState.items.map { .item($0.id) } + [.addItem], toSection: .items)
        snapshot.appendItems([.subtotal, .tax, .tip, .total], toSection: .totals)

        // Rows whose identity stayed the same but whose text changed need reconfiguring.
        let oldItems = Dictionary(uniqueKeysWithValues: oldState.items.map { ($0.id, $0) })
        var changed = newState.items
            .filter { oldItems[$0.id] != nil && oldItems[$0.id] != $0 }
            .map { Row.item($0.id) }
        changed += [.subtotal, .tax, .tip, .total]
        if oldState.warning != nil, newState.warning != nil { changed.append(.warning) }
        snapshot.reconfigureItems(changed)

        dataSource.apply(snapshot, animatingDifferences: view.window != nil)
    }

    // MARK: - Collection view

    private func configureHierarchy() {
        collectionView.backgroundColor = .clear
        collectionView.delegate = self
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        actionBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(collectionView)
        view.addSubview(actionBar)

        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: view.topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: actionBar.topAnchor),

            actionBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            actionBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            actionBar.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    private func makeLayout() -> UICollectionViewLayout {
        var configuration = UICollectionLayoutListConfiguration(appearance: .insetGrouped)
        configuration.headerMode = .supplementary
        configuration.trailingSwipeActionsConfigurationProvider = { [weak self] indexPath in
            guard let self, case .item(let id) = dataSource.itemIdentifier(for: indexPath) else { return nil }
            let delete = UIContextualAction(style: .destructive, title: String(localized: "Delete")) { [weak self] _, _, completion in
                self?.viewModel.deleteItem(id: id)
                completion(true)
            }
            delete.image = UIImage(systemName: "trash")
            return UISwipeActionsConfiguration(actions: [delete])
        }
        return UICollectionViewCompositionalLayout.list(using: configuration)
    }

    private func configureDataSource() {
        let warningCell = UICollectionView.CellRegistration<UICollectionViewListCell, Row> { [weak self] cell, _, _ in
            var content = UIListContentConfiguration.subtitleCell()
            content.image = UIImage(systemName: "exclamationmark.triangle.fill")
            content.imageProperties.tintColor = .systemOrange
            content.text = String(localized: "Check the items")
            content.textProperties.font = .preferredFont(forTextStyle: .headline)
            content.secondaryText = self?.state.warning
            content.secondaryTextProperties.color = .secondaryLabel
            cell.contentConfiguration = content
        }

        let itemCell = UICollectionView.CellRegistration<UICollectionViewListCell, LineItem.ID> { [weak self] cell, _, id in
            guard let row = self?.state.items.first(where: { $0.id == id }) else { return }
            var content = UIListContentConfiguration.valueCell()
            content.text = row.name
            content.secondaryText = row.price
            content.secondaryTextProperties.color = row.isDiscount ? .systemGreen : .secondaryLabel
            content.secondaryTextProperties.font = .monospacedDigitSystemFont(
                ofSize: UIFont.preferredFont(forTextStyle: .body).pointSize,
                weight: .regular
            )
            content.secondaryTextProperties.adjustsFontForContentSizeCategory = true
            cell.contentConfiguration = content
            cell.accessories = [.disclosureIndicator()]
            cell.accessibilityHint = String(localized: "Edits the item. Swipe up or down for more actions.")
        }

        let addItemCell = UICollectionView.CellRegistration<UICollectionViewListCell, Row> { cell, _, _ in
            var content = UIListContentConfiguration.cell()
            content.image = UIImage(systemName: "plus.circle.fill")
            content.text = String(localized: "Add Item")
            content.textProperties.color = .tintColor
            cell.contentConfiguration = content
            cell.accessibilityTraits = .button
        }

        let totalCell = UICollectionView.CellRegistration<UICollectionViewListCell, Row> { [weak self] cell, _, row in
            guard let self else { return }
            var content = UIListContentConfiguration.valueCell()
            content.secondaryTextProperties.font = .monospacedDigitSystemFont(
                ofSize: UIFont.preferredFont(forTextStyle: .body).pointSize,
                weight: .regular
            )
            content.secondaryTextProperties.adjustsFontForContentSizeCategory = true
            cell.accessories = []
            switch row {
            case .subtotal:
                content.text = String(localized: "Subtotal")
                content.secondaryText = state.subtotal
            case .tax:
                content.text = String(localized: "Tax")
                content.secondaryText = state.tax
                cell.accessories = [.disclosureIndicator()]
            case .tip:
                content.text = String(localized: "Tip · \(state.tipDetail)")
                content.secondaryText = state.tip
                cell.accessories = [.disclosureIndicator()]
            case .total:
                content.text = String(localized: "Total")
                content.textProperties.font = .preferredFont(forTextStyle: .headline)
                content.secondaryText = state.total
                content.secondaryTextProperties.font = .preferredFont(forTextStyle: .headline)
                content.secondaryTextProperties.color = .label
            default:
                break
            }
            cell.contentConfiguration = content
        }

        dataSource = UICollectionViewDiffableDataSource(collectionView: collectionView) { collectionView, indexPath, row in
            switch row {
            case .warning:
                collectionView.dequeueConfiguredReusableCell(using: warningCell, for: indexPath, item: row)
            case .item(let id):
                collectionView.dequeueConfiguredReusableCell(using: itemCell, for: indexPath, item: id)
            case .addItem:
                collectionView.dequeueConfiguredReusableCell(using: addItemCell, for: indexPath, item: row)
            case .subtotal, .tax, .tip, .total:
                collectionView.dequeueConfiguredReusableCell(using: totalCell, for: indexPath, item: row)
            }
        }

        let header = UICollectionView.SupplementaryRegistration<UICollectionViewListCell>(
            elementKind: UICollectionView.elementKindSectionHeader
        ) { [weak self] header, _, indexPath in
            var content = Self.headerConfiguration()
            switch self?.dataSource.sectionIdentifier(for: indexPath.section) {
            case .items: content.text = String(localized: "Items")
            case .totals: content.text = String(localized: "Tax, Tip & Total")
            case .warning, nil: content.text = nil
            }
            header.contentConfiguration = content
        }
        dataSource.supplementaryViewProvider = { collectionView, _, indexPath in
            collectionView.dequeueConfiguredReusableSupplementary(using: header, for: indexPath)
        }
    }

    private static func headerConfiguration() -> UIListContentConfiguration {
        if #available(iOS 18.0, *) {
            .header()
        } else {
            .groupedHeader()
        }
    }

    // MARK: - Presenting editors

    private func presentItemEditor(for id: LineItem.ID?) {
        presentFormSheet(ItemEditorViewController(viewModel: viewModel.makeItemEditor(for: id)))
    }

    private func presentRename() {
        let alert = UIAlertController(title: String(localized: "Rename Split"), message: nil, preferredStyle: .alert)
        alert.addTextField { [weak self] field in
            field.text = self?.viewModel.title
            field.autocapitalizationType = .words
            field.clearButtonMode = .whileEditing
        }
        alert.addAction(UIAlertAction(title: String(localized: "Cancel"), style: .cancel))
        alert.addAction(UIAlertAction(title: String(localized: "Save"), style: .default) { [weak self, weak alert] _ in
            self?.viewModel.rename(to: alert?.textFields?.first?.text ?? "")
        })
        present(alert, animated: true)
    }
}

// MARK: - UICollectionViewDelegate

extension ReviewViewController: UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, shouldSelectItemAt indexPath: IndexPath) -> Bool {
        switch dataSource.itemIdentifier(for: indexPath) {
        case .item, .addItem, .tax, .tip: true
        default: false
        }
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: true)
        switch dataSource.itemIdentifier(for: indexPath) {
        case .item(let id):
            presentItemEditor(for: id)
        case .addItem:
            presentItemEditor(for: nil)
        case .tax:
            presentFormSheet(TaxEditorViewController(viewModel: viewModel.makeTaxEditor()))
        case .tip:
            presentFormSheet(TipEditorViewController(viewModel: viewModel.makeTipEditor()))
        default:
            break
        }
    }
}
