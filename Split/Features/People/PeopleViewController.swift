import Combine
import SplitKit
import UIKit

/// Lists the people splitting the bill, with a name field at the top for adding more.
final class PeopleViewController: UIViewController {
    private enum Section: Hashable {
        case entry
        case people
    }

    private enum Row: Hashable {
        case entry
        case person(Person.ID)
    }

    private let viewModel: PeopleViewModel
    private var state: PeopleViewModel.State
    private var cancellables = Set<AnyCancellable>()

    private lazy var collectionView = UICollectionView(frame: .zero, collectionViewLayout: makeLayout())
    private var dataSource: UICollectionViewDiffableDataSource<Section, Row>!
    private let actionBar = PrimaryActionBar()
    /// The entry row is never reconfigured (that would wipe what's being typed), so its
    /// error message is set on the cell directly.
    private weak var entryCell: NameEntryCell?

    init(viewModel: PeopleViewModel) {
        self.viewModel = viewModel
        self.state = viewModel.state
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        title = String(localized: "People")
        view.backgroundColor = .systemGroupedBackground
        navigationItem.largeTitleDisplayMode = .never

        configureHierarchy()
        configureDataSource()

        actionBar.onTap = { [weak self] in self?.viewModel.continueTapped() }

        viewModel.$state
            .sink { [weak self] in self?.render($0) }
            .store(in: &cancellables)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // Straight into typing names the first time; not when coming back from Assign.
        if state.people.isEmpty {
            entryCell?.textField.becomeFirstResponder()
        }
    }

    // MARK: - Rendering

    private func render(_ newState: PeopleViewModel.State) {
        let oldState = state
        state = newState

        actionBar.update(
            title: String(localized: "Assign Items"),
            subtitle: newState.continueSubtitle,
            isEnabled: newState.canContinue
        )
        entryCell?.setError(newState.entryError)

        var snapshot = NSDiffableDataSourceSnapshot<Section, Row>()
        snapshot.appendSections([.entry])
        snapshot.appendItems([.entry], toSection: .entry)
        if !newState.people.isEmpty {
            snapshot.appendSections([.people])
            snapshot.appendItems(newState.people.map { .person($0.id) }, toSection: .people)
        }

        let oldPeople = Dictionary(uniqueKeysWithValues: oldState.people.map { ($0.id, $0) })
        let changed = newState.people
            .filter { oldPeople[$0.id] != nil && oldPeople[$0.id] != $0 }
            .map { Row.person($0.id) }
        snapshot.reconfigureItems(changed)

        dataSource.apply(snapshot, animatingDifferences: view.window != nil)
    }

    // MARK: - Collection view

    private func configureHierarchy() {
        collectionView.backgroundColor = .clear
        collectionView.delegate = self
        collectionView.keyboardDismissMode = .interactive
        // Lets the entry cell grow when its error message appears.
        collectionView.selfSizingInvalidation = .enabledIncludingConstraints
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        actionBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(collectionView)
        view.addSubview(actionBar)

        // The bar rides on top of the keyboard while names are typed, so "Assign Items" is
        // always reachable. With the keyboard hidden, the guide sits at the bottom of the
        // screen and the bar handles the home indicator itself.
        view.keyboardLayoutGuide.usesBottomSafeArea = false

        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: view.topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: actionBar.topAnchor),

            actionBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            actionBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            actionBar.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
        ])
    }

    private func makeLayout() -> UICollectionViewLayout {
        var configuration = UICollectionLayoutListConfiguration(appearance: .insetGrouped)
        configuration.headerMode = .supplementary
        configuration.footerMode = .supplementary
        configuration.trailingSwipeActionsConfigurationProvider = { [weak self] indexPath in
            guard let self, case .person(let id) = dataSource.itemIdentifier(for: indexPath) else { return nil }
            let remove = UIContextualAction(style: .destructive, title: String(localized: "Remove")) { [weak self] _, _, completion in
                self?.viewModel.removePerson(id: id)
                completion(true)
            }
            remove.image = UIImage(systemName: "person.badge.minus")
            return UISwipeActionsConfiguration(actions: [remove])
        }
        return UICollectionViewCompositionalLayout.list(using: configuration)
    }

    private func configureDataSource() {
        let entryCellRegistration = UICollectionView.CellRegistration<NameEntryCell, Row> { [weak self] cell, _, _ in
            cell.onSubmit = { name in
                let added = self?.viewModel.addPerson(named: name) ?? false
                if added { Haptics.light() }
                return added
            }
            cell.onTextChange = { self?.viewModel.entryTextChanged() }
            cell.setError(self?.state.entryError)
            self?.entryCell = cell
        }

        let personCell = UICollectionView.CellRegistration<PersonListCell, Person.ID> { [weak self] cell, _, id in
            guard let self, let row = state.people.first(where: { $0.id == id }) else { return }
            cell.avatar.configure(initials: row.initials, color: row.color)

            var content = UIListContentConfiguration.subtitleCell()
            content.text = row.name
            content.secondaryText = row.detail
            content.secondaryTextProperties.color = .secondaryLabel
            cell.contentConfiguration = content
            cell.accessories = [cell.avatarAccessory, .disclosureIndicator()]
            cell.accessibilityHint = String(localized: "Edits name and color.")
        }

        dataSource = UICollectionViewDiffableDataSource(collectionView: collectionView) { collectionView, indexPath, row in
            switch row {
            case .entry:
                collectionView.dequeueConfiguredReusableCell(using: entryCellRegistration, for: indexPath, item: row)
            case .person(let id):
                collectionView.dequeueConfiguredReusableCell(using: personCell, for: indexPath, item: id)
            }
        }

        let header = UICollectionView.SupplementaryRegistration<UICollectionViewListCell>(
            elementKind: UICollectionView.elementKindSectionHeader
        ) { [weak self] header, _, indexPath in
            var content = UIListContentConfiguration.groupedHeader()
            if self?.dataSource.sectionIdentifier(for: indexPath.section) == .people {
                content.text = String(localized: "At the Table")
            }
            header.contentConfiguration = content
        }
        let footer = UICollectionView.SupplementaryRegistration<UICollectionViewListCell>(
            elementKind: UICollectionView.elementKindSectionFooter
        ) { [weak self] footer, _, indexPath in
            var content = UIListContentConfiguration.groupedFooter()
            if self?.dataSource.sectionIdentifier(for: indexPath.section) == .entry {
                content.text = String(localized: "Add everyone at the table, including yourself.")
            }
            footer.contentConfiguration = content
        }
        dataSource.supplementaryViewProvider = { collectionView, kind, indexPath in
            collectionView.dequeueConfiguredReusableSupplementary(
                using: kind == UICollectionView.elementKindSectionHeader ? header : footer,
                for: indexPath
            )
        }
    }
}

// MARK: - UICollectionViewDelegate

extension PeopleViewController: UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, shouldSelectItemAt indexPath: IndexPath) -> Bool {
        if case .person = dataSource.itemIdentifier(for: indexPath) { true } else { false }
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: true)
        guard case .person(let id) = dataSource.itemIdentifier(for: indexPath),
              let editor = viewModel.makePersonEditor(for: id) else { return }
        presentFormSheet(PersonEditorViewController(viewModel: editor))
    }
}
