import Combine
import SplitKit
import UIKit

/// Shows what each person owes. Each person is an expandable row; expanding it shows the
/// items, tax and tip that make up their total.
final class SummaryViewController: UIViewController {
    private enum Section: Hashable {
        case overview
        case person(Person.ID)
    }

    private enum Row: Hashable {
        case overview
        case person(Person.ID)
        case line(SummaryViewModel.Line.ID)
    }

    private let viewModel: SummaryViewModel
    private var state: SummaryViewModel.State
    private var cancellables = Set<AnyCancellable>()

    private lazy var collectionView = UICollectionView(frame: .zero, collectionViewLayout: makeLayout())
    private var dataSource: UICollectionViewDiffableDataSource<Section, Row>!
    private let actionBar = PrimaryActionBar()
    private lazy var shareButton = UIBarButtonItem(
        systemItem: .action,
        primaryAction: UIAction { [weak self] _ in self?.presentShareSheet() }
    )
    /// Everyone starts expanded; this remembers who the user collapsed, so a re-render
    /// doesn't open them again.
    private var collapsedPeople = Set<Person.ID>()

    init(viewModel: SummaryViewModel) {
        self.viewModel = viewModel
        self.state = viewModel.state
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        title = String(localized: "Summary")
        view.backgroundColor = .systemGroupedBackground
        navigationItem.largeTitleDisplayMode = .never
        shareButton.accessibilityLabel = String(localized: "Share split")
        navigationItem.rightBarButtonItem = shareButton

        configureHierarchy()
        configureDataSource()

        actionBar.update(
            title: String(localized: "Save Split"),
            subtitle: String(localized: "Keeps it in your history"),
            isEnabled: true
        )
        actionBar.onTap = { [weak self] in self?.viewModel.doneTapped() }

        viewModel.$state
            .sink { [weak self] in self?.render($0) }
            .store(in: &cancellables)
    }

    override func updateContentUnavailableConfiguration(using configurationState: UIContentUnavailableConfigurationState) {
        guard let message = state.errorMessage else {
            contentUnavailableConfiguration = nil
            return
        }
        var configuration = UIContentUnavailableConfiguration.empty()
        configuration.image = UIImage(systemName: "person.crop.circle.badge.questionmark")
        configuration.text = String(localized: "Not ready to split")
        configuration.secondaryText = message
        contentUnavailableConfiguration = configuration
    }

    // MARK: - Rendering

    private func render(_ newState: SummaryViewModel.State) {
        let isFirstRender = dataSource.snapshot().numberOfSections == 0
        state = newState

        shareButton.isEnabled = newState.shareText != nil
        collectionView.isHidden = newState.errorMessage != nil
        setNeedsUpdateContentUnavailableConfiguration()

        var snapshot = NSDiffableDataSourceSnapshot<Section, Row>()
        snapshot.appendSections([.overview] + newState.people.map { .person($0.id) })
        snapshot.appendItems([.overview], toSection: .overview)
        // Rows keep their identity between renders, so ask for every one to be redrawn
        // with the new text.
        if !isFirstRender {
            snapshot.reconfigureItems([.overview])
        }
        dataSource.apply(snapshot, animatingDifferences: false)

        // Each person's section is an outline: the person, with their lines as children.
        for person in newState.people {
            var section = NSDiffableDataSourceSectionSnapshot<Row>()
            let parent = Row.person(person.id)
            section.append([parent])
            section.append(person.lines.map { .line($0.id) }, to: parent)
            if !collapsedPeople.contains(person.id) {
                section.expand([parent])
            }
            dataSource.apply(section, to: .person(person.id), animatingDifferences: false)
        }
        if !isFirstRender {
            var refreshed = dataSource.snapshot()
            refreshed.reconfigureItems(refreshed.itemIdentifiers)
            dataSource.apply(refreshed, animatingDifferences: false)
        }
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
        UICollectionViewCompositionalLayout { [weak self] sectionIndex, environment in
            var configuration = UICollectionLayoutListConfiguration(appearance: .insetGrouped)
            // The explanation of how tax and tip were split sits under the total.
            let isOverview = self?.dataSource.sectionIdentifier(for: sectionIndex) == .overview
            configuration.footerMode = isOverview && self?.state.footnote != nil ? .supplementary : .none
            return NSCollectionLayoutSection.list(using: configuration, layoutEnvironment: environment)
        }
    }

    private func configureDataSource() {
        let overviewCell = UICollectionView.CellRegistration<UICollectionViewListCell, Row> { [weak self] cell, _, _ in
            guard let self else { return }
            var content = UIListContentConfiguration.subtitleCell()
            content.text = state.total
            content.textProperties.font = .monospacedDigits(forTextStyle: .largeTitle, weight: .bold)
            content.textProperties.adjustsFontForContentSizeCategory = true
            content.secondaryText = state.subtitle
            content.secondaryTextProperties.color = .secondaryLabel
            content.textToSecondaryTextVerticalPadding = 4
            content.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 16, leading: 0, bottom: 16, trailing: 0)
            cell.contentConfiguration = content
            cell.accessibilityLabel = String(localized: "Total \(state.total). \(state.subtitle)")
            cell.accessibilityTraits = .header
        }

        let personCell = UICollectionView.CellRegistration<PersonListCell, Person.ID> { [weak self] cell, _, id in
            guard let self, let person = state.people.first(where: { $0.id == id }) else { return }
            cell.avatar.configure(initials: person.initials, color: person.color)
            cell.accessibilityLabel = person.accessibilityLabel

            cell.configurationUpdateHandler = { cell, state in
                guard let cell = cell as? PersonListCell else { return }
                // A custom label replaces what the outline accessory would say, so add the
                // expanded state back for VoiceOver.
                cell.accessibilityValue = state.isExpanded ? String(localized: "Expanded") : String(localized: "Collapsed")
                cell.accessibilityHint = state.isExpanded
                    ? String(localized: "Hides the breakdown.")
                    : String(localized: "Shows what makes up this total.")
                let isStacked = state.prefersStackedLayout
                var content = UIListContentConfiguration.subtitleCell()
                content.text = isStacked ? "\(person.name)\n\(person.total)" : person.name
                content.textProperties.font = .preferredFont(forTextStyle: .headline)
                content.secondaryText = person.detail
                content.secondaryTextProperties.color = .secondaryLabel
                cell.contentConfiguration = content

                var accessories = [cell.avatarAccessory]
                if !isStacked {
                    accessories.append(.label(text: person.total, options: .init(
                        tintColor: .label,
                        font: .monospacedDigits(forTextStyle: .headline, weight: .semibold),
                        adjustsFontForContentSizeCategory: true
                    )))
                }
                // Tapping anywhere on the row expands or collapses the breakdown.
                accessories.append(.outlineDisclosure(options: .init(style: .cell)))
                cell.accessories = accessories
            }
        }

        let lineCell = UICollectionView.CellRegistration<UICollectionViewListCell, SummaryViewModel.Line.ID> { [weak self] cell, _, id in
            guard let self,
                  let line = state.people.first(where: { $0.id == id.person })?.lines.first(where: { $0.id == id }) else { return }
            cell.configurationUpdateHandler = { cell, state in
                guard let cell = cell as? UICollectionViewListCell else { return }
                let isStacked = state.prefersStackedLayout
                var content = UIListContentConfiguration.subtitleCell()
                content.text = line.title
                content.secondaryText = isStacked
                    ? [line.detail, line.amount].compactMap { $0 }.joined(separator: "\n")
                    : line.detail
                content.secondaryTextProperties.color = .secondaryLabel
                cell.contentConfiguration = content
                cell.accessories = isStacked ? [] : [
                    .label(text: line.amount, options: .init(
                        font: .monospacedDigits(forTextStyle: .body),
                        adjustsFontForContentSizeCategory: true
                    )),
                ]
            }
            cell.accessibilityLabel = [line.title, line.detail, line.amount].compactMap { $0 }.joined(separator: ", ")
        }

        dataSource = UICollectionViewDiffableDataSource(collectionView: collectionView) { collectionView, indexPath, row in
            switch row {
            case .overview:
                collectionView.dequeueConfiguredReusableCell(using: overviewCell, for: indexPath, item: row)
            case .person(let id):
                collectionView.dequeueConfiguredReusableCell(using: personCell, for: indexPath, item: id)
            case .line(let id):
                collectionView.dequeueConfiguredReusableCell(using: lineCell, for: indexPath, item: id)
            }
        }

        let footer = UICollectionView.SupplementaryRegistration<UICollectionViewListCell>(
            elementKind: UICollectionView.elementKindSectionFooter
        ) { [weak self] footer, _, _ in
            var content = UIListContentConfiguration.groupedFooter()
            content.text = self?.state.footnote
            footer.contentConfiguration = content
        }
        dataSource.supplementaryViewProvider = { collectionView, _, indexPath in
            collectionView.dequeueConfiguredReusableSupplementary(using: footer, for: indexPath)
        }

        dataSource.sectionSnapshotHandlers.willCollapseItem = { [weak self] row in
            if case .person(let id) = row { self?.collapsedPeople.insert(id) }
        }
        dataSource.sectionSnapshotHandlers.willExpandItem = { [weak self] row in
            if case .person(let id) = row { self?.collapsedPeople.remove(id) }
        }
    }

    // MARK: - Sharing

    private func presentShareSheet() {
        guard let text = state.shareText else { return }
        let activity = UIActivityViewController(activityItems: [text], applicationActivities: nil)
        activity.popoverPresentationController?.sourceItem = shareButton
        present(activity, animated: true)
    }
}

// MARK: - UICollectionViewDelegate

extension SummaryViewController: UICollectionViewDelegate {
    /// Only people rows respond to taps, to expand or collapse; the outline accessory does
    /// the toggling.
    func collectionView(_ collectionView: UICollectionView, shouldSelectItemAt indexPath: IndexPath) -> Bool {
        if case .person = dataSource.itemIdentifier(for: indexPath) { true } else { false }
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: true)
    }
}
