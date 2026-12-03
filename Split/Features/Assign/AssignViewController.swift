import Combine
import SplitKit
import UIKit

/// Assigns items to people: a scrolling strip of people at the top, the items below.
/// Pick a person, then tap the items they had.
final class AssignViewController: UIViewController {
    private enum Section: Int, Hashable {
        case people
        case items
    }

    private enum Row: Hashable {
        case person(Person.ID)
        case item(LineItem.ID)
    }

    private let viewModel: AssignViewModel
    private var state: AssignViewModel.State
    private var cancellables = Set<AnyCancellable>()

    private lazy var collectionView = UICollectionView(frame: .zero, collectionViewLayout: makeLayout())
    private var dataSource: UICollectionViewDiffableDataSource<Section, Row>!
    private let actionBar = PrimaryActionBar()

    init(viewModel: AssignViewModel) {
        self.viewModel = viewModel
        self.state = viewModel.state
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        title = String(localized: "Assign Items")
        view.backgroundColor = .systemGroupedBackground
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.rightBarButtonItem = makeMoreMenuButton()

        configureHierarchy()
        configureDataSource()

        actionBar.onTap = { [weak self] in self?.viewModel.continueTapped() }

        viewModel.$state
            .sink { [weak self] in self?.render($0) }
            .store(in: &cancellables)
    }

    // MARK: - Rendering

    private func render(_ newState: AssignViewModel.State) {
        let oldState = state
        state = newState

        actionBar.update(
            title: String(localized: "See Summary"),
            subtitle: newState.continueSubtitle,
            isEnabled: newState.canContinue
        )

        var snapshot = NSDiffableDataSourceSnapshot<Section, Row>()
        snapshot.appendSections([.people, .items])
        snapshot.appendItems(newState.people.map { .person($0.id) }, toSection: .people)
        snapshot.appendItems(newState.items.map { .item($0.id) }, toSection: .items)

        let oldPeople = Dictionary(uniqueKeysWithValues: oldState.people.map { ($0.id, $0) })
        let oldItems = Dictionary(uniqueKeysWithValues: oldState.items.map { ($0.id, $0) })
        let changedPeople = newState.people
            .filter { oldPeople[$0.id] != nil && oldPeople[$0.id] != $0 }
            .map { Row.person($0.id) }
        let changedItems = newState.items
            .filter { oldItems[$0.id] != nil && oldItems[$0.id] != $0 }
            .map { Row.item($0.id) }
        snapshot.reconfigureItems(changedPeople + changedItems)

        dataSource.apply(snapshot, animatingDifferences: view.window != nil)

        // The items header shows the unassigned count, and headers aren't part of the
        // snapshot, so update the visible one directly.
        if oldState.itemsHeader != newState.itemsHeader,
           let header = collectionView.supplementaryView(
               forElementKind: UICollectionView.elementKindSectionHeader,
               at: IndexPath(item: 0, section: Section.items.rawValue)
           ) as? UICollectionViewListCell {
            configureHeader(header, for: .items)
        }
    }

    // MARK: - Layout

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

    /// Two kinds of section in one layout, which is what the compositional layout is for:
    /// people scroll sideways in their own row (an orthogonal section), and items are a
    /// standard inset-grouped list.
    private func makeLayout() -> UICollectionViewLayout {
        UICollectionViewCompositionalLayout { [weak self] sectionIndex, environment in
            switch Section(rawValue: sectionIndex) {
            case .people:
                return Self.makePeopleSection(environment: environment)
            case .items, nil:
                var configuration = UICollectionLayoutListConfiguration(appearance: .insetGrouped)
                configuration.headerMode = .supplementary
                configuration.trailingSwipeActionsConfigurationProvider = { [weak self] indexPath in
                    self?.swipeActions(for: indexPath)
                }
                return NSCollectionLayoutSection.list(using: configuration, layoutEnvironment: environment)
            }
        }
    }

    private static func makePeopleSection(environment: NSCollectionLayoutEnvironment) -> NSCollectionLayoutSection {
        // Estimated sizes, so each chip is as wide as its name and grows with Dynamic Type.
        let size = NSCollectionLayoutSize(widthDimension: .estimated(120), heightDimension: .estimated(52))
        let item = NSCollectionLayoutItem(layoutSize: size)
        let group = NSCollectionLayoutGroup.horizontal(layoutSize: size, subitems: [item])

        let section = NSCollectionLayoutSection(group: group)
        section.orthogonalScrollingBehavior = .continuous
        section.interGroupSpacing = 8

        // Line the chips up with the inset-grouped list below.
        let inset = environment.traitCollection.horizontalSizeClass == .regular ? 20.0 : 16.0
        section.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: inset, bottom: 8, trailing: inset)

        let header = NSCollectionLayoutBoundarySupplementaryItem(
            layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .estimated(36)),
            elementKind: UICollectionView.elementKindSectionHeader,
            alignment: .top
        )
        section.boundarySupplementaryItems = [header]
        return section
    }

    // MARK: - Data source

    private func configureDataSource() {
        let personCell = UICollectionView.CellRegistration<PersonChipCell, Person.ID> { [weak self] cell, _, id in
            guard let chip = self?.state.people.first(where: { $0.id == id }) else { return }
            cell.configure(with: chip)
        }

        let itemCell = UICollectionView.CellRegistration<AssignItemCell, LineItem.ID> { [weak self] cell, _, id in
            guard let self, let row = state.items.first(where: { $0.id == id }) else { return }
            cell.configure(with: row, selectedColor: state.selectedPerson?.color.uiColor)
            cell.accessibilityCustomActions = accessibilityActions(for: row)
        }

        dataSource = UICollectionViewDiffableDataSource(collectionView: collectionView) { collectionView, indexPath, row in
            switch row {
            case .person(let id):
                collectionView.dequeueConfiguredReusableCell(using: personCell, for: indexPath, item: id)
            case .item(let id):
                collectionView.dequeueConfiguredReusableCell(using: itemCell, for: indexPath, item: id)
            }
        }

        let header = UICollectionView.SupplementaryRegistration<UICollectionViewListCell>(
            elementKind: UICollectionView.elementKindSectionHeader
        ) { [weak self] header, _, indexPath in
            guard let section = Section(rawValue: indexPath.section) else { return }
            self?.configureHeader(header, for: section)
        }
        dataSource.supplementaryViewProvider = { collectionView, _, indexPath in
            collectionView.dequeueConfiguredReusableSupplementary(using: header, for: indexPath)
        }
    }

    private func configureHeader(_ header: UICollectionViewListCell, for section: Section) {
        var content = UIListContentConfiguration.groupedHeader()
        switch section {
        case .people:
            content.text = String(localized: "Tap a person, then the items they had")
            // This header sits in a custom section, not a list section, so it doesn't get the
            // list's text inset; add it so both headers start at the same x.
            content.directionalLayoutMargins.leading = 20
        case .items:
            content.text = state.itemsHeader
        }
        header.contentConfiguration = content
    }

    // MARK: - Item actions

    /// Swipe actions: share with everyone, or clear. The same actions are in the context
    /// menu; swiping is faster, the menu is easier to discover.
    private func swipeActions(for indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        guard case .item(let id) = dataSource.itemIdentifier(for: indexPath),
              let row = state.items.first(where: { $0.id == id }) else { return nil }

        let everyone = UIContextualAction(style: .normal, title: String(localized: "Everyone")) { [weak self] _, _, completion in
            self?.viewModel.shareWithEveryone(itemID: id)
            completion(true)
        }
        everyone.image = UIImage(systemName: "person.3.fill")
        everyone.backgroundColor = .tintColor

        guard row.isAssigned else { return UISwipeActionsConfiguration(actions: [everyone]) }
        let clear = UIContextualAction(style: .destructive, title: String(localized: "Clear")) { [weak self] _, _, completion in
            self?.viewModel.clearAssignees(itemID: id)
            completion(true)
        }
        clear.image = UIImage(systemName: "xmark.circle")
        return UISwipeActionsConfiguration(actions: [clear, everyone])
    }

    /// VoiceOver users can pick exactly who shares an item without changing the selected
    /// person: swipe up or down on the item for "Add Ben", "Remove Ana", and so on.
    private func accessibilityActions(for row: AssignViewModel.ItemRow) -> [UIAccessibilityCustomAction] {
        let itemID = row.id
        let assigned = Set(row.assignees.map(\.id))
        var actions = state.people.map { chip in
            let name = assigned.contains(chip.id)
                ? String(localized: "Remove \(chip.name)")
                : String(localized: "Add \(chip.name)")
            return UIAccessibilityCustomAction(name: name) { [weak self] _ in
                self?.announce(self?.viewModel.toggle(personID: chip.id, onItem: itemID))
                return true
            }
        }
        actions.append(UIAccessibilityCustomAction(name: String(localized: "Share with everyone")) { [weak self] _ in
            self?.viewModel.shareWithEveryone(itemID: itemID)
            return true
        })
        return actions
    }

    /// VoiceOver doesn't reread a row whose label changed under it, so say what happened.
    private func announce(_ message: String?) {
        guard let message, UIAccessibility.isVoiceOverRunning else { return }
        UIAccessibility.post(notification: .announcement, argument: message)
    }

    private func makeMoreMenuButton() -> UIBarButtonItem {
        // Built each time it opens, so "Share Unassigned" is enabled only when it applies.
        let menu = UIMenu(children: [
            UIDeferredMenuElement.uncached { [weak self] completion in
                guard let self else { return completion([]) }
                let shareRest = UIAction(
                    title: String(localized: "Share Unassigned with Everyone"),
                    image: UIImage(systemName: "person.3"),
                    attributes: state.unassignedCount == 0 ? .disabled : []
                ) { [weak self] _ in self?.viewModel.shareUnassignedWithEveryone() }
                let clearAll = UIAction(
                    title: String(localized: "Clear All Assignments"),
                    image: UIImage(systemName: "arrow.counterclockwise"),
                    attributes: state.items.contains(where: \.isAssigned) ? .destructive : [.destructive, .disabled]
                ) { [weak self] _ in self?.viewModel.clearAllAssignments() }
                completion([shareRest, clearAll])
            },
        ])
        let button = UIBarButtonItem(image: UIImage(systemName: "ellipsis.circle"), menu: menu)
        button.accessibilityLabel = String(localized: "More")
        return button
    }
}

// MARK: - UICollectionViewDelegate

extension AssignViewController: UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: false)
        switch dataSource.itemIdentifier(for: indexPath) {
        case .person(let id):
            guard id != state.selectedPerson?.id else { return }
            Haptics.selection()
            viewModel.selectPerson(id: id)
            collectionView.scrollToItem(at: indexPath, at: .centeredHorizontally, animated: !UIAccessibility.isReduceMotionEnabled)
        case .item(let id):
            Haptics.selection()
            announce(viewModel.itemTapped(id: id))
        case nil:
            break
        }
    }

    func collectionView(
        _ collectionView: UICollectionView,
        contextMenuConfigurationForItemsAt indexPaths: [IndexPath],
        point: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard indexPaths.count == 1,
              case .item(let id) = dataSource.itemIdentifier(for: indexPaths[0]),
              let row = state.items.first(where: { $0.id == id }) else { return nil }

        return UIContextMenuConfiguration(actionProvider: { [weak self] _ in
            guard let self else { return nil }
            let assigned = Set(row.assignees.map(\.id))
            let people = state.people.map { chip in
                UIAction(title: chip.name, state: assigned.contains(chip.id) ? .on : .off) { [weak self] _ in
                    self?.viewModel.toggle(personID: chip.id, onItem: id)
                }
            }
            let everyone = UIAction(title: String(localized: "Everyone"), image: UIImage(systemName: "person.3")) { [weak self] _ in
                self?.viewModel.shareWithEveryone(itemID: id)
            }
            let clear = UIAction(
                title: String(localized: "Clear"),
                image: UIImage(systemName: "xmark.circle"),
                attributes: row.isAssigned ? .destructive : [.destructive, .disabled]
            ) { [weak self] _ in
                self?.viewModel.clearAssignees(itemID: id)
            }
            return UIMenu(title: row.name, children: [
                UIMenu(options: .displayInline, children: people),
                UIMenu(options: .displayInline, children: [everyone, clear]),
            ])
        })
    }
}
