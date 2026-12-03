import Foundation
import SplitKit
import Testing
@testable import Split

/// An in-memory repository. An actor, so it's `Sendable` like the real one, and failures
/// can be switched on per test.
private actor FakeRepository: SplitRepository {
    var bills: [Bill] = []
    var failLoading = false
    var failDeleting = false
    private(set) var deletedIDs: [UUID] = []

    init(bills: [Bill] = []) {
        self.bills = bills
    }

    func setFailDeleting(_ fail: Bool) { failDeleting = fail }
    func setFailLoading(_ fail: Bool) { failLoading = fail }

    func summaries() async throws -> [SplitSummary] {
        if failLoading { throw RepositoryError.unavailable }
        return bills
            .sorted { $0.createdAt > $1.createdAt }
            .map { SplitSummary(id: $0.id, title: $0.title, createdAt: $0.createdAt, total: $0.total, people: $0.people) }
    }

    func bill(id: UUID) async throws -> Bill? {
        if failLoading { throw RepositoryError.unavailable }
        return bills.first { $0.id == id }
    }

    func save(_ bill: Bill) async throws {
        bills.removeAll { $0.id == bill.id }
        bills.append(bill)
    }

    func delete(id: UUID) async throws {
        if failDeleting { throw RepositoryError.unavailable }
        deletedIDs.append(id)
        bills.removeAll { $0.id == id }
    }
}

@MainActor
@Suite("HistoryViewModel")
struct HistoryViewModelTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func bill(_ title: String, _ iso: String, people: [String] = ["Ana", "Ben"], total: String = "10.00") -> Bill {
        let item = LineItem(name: "Food", price: dec(total))
        return Bill(
            title: title,
            createdAt: ISO8601DateFormatter().date(from: iso)!,
            items: [item],
            people: people.map { Person(name: $0, color: .blue) }
        )
    }

    private func makeViewModel(_ bills: [Bill]) -> (HistoryViewModel, FakeRepository) {
        let repository = FakeRepository(bills: bills)
        return (HistoryViewModel(repository: repository, formatter: .unitedStates, calendar: calendar), repository)
    }

    @Test("Starts loading, then shows empty when nothing is saved")
    func empty() async {
        let (viewModel, _) = makeViewModel([])
        #expect(viewModel.content == .loading)
        await viewModel.reload()
        #expect(viewModel.content == .empty)
    }

    @Test("Groups splits by month, newest first, with readable rows")
    func sections() async throws {
        let (viewModel, _) = makeViewModel([
            bill("Lunch", "2026-02-10T12:00:00Z", people: ["Ana"], total: "12.00"),
            bill("Dinner", "2026-03-14T19:00:00Z", people: ["Ana", "Ben", "Chloe"], total: "54.60"),
            bill("Brunch", "2026-03-02T11:00:00Z"),
        ])
        await viewModel.reload()

        guard case .loaded(let sections) = viewModel.content else {
            Issue.record("Expected a loaded list")
            return
        }
        #expect(sections.map(\.title) == ["March 2026", "February 2026"])
        #expect(sections.map { $0.rows.map(\.title) } == [["Dinner", "Brunch"], ["Lunch"]])

        let dinner = sections[0].rows[0]
        #expect(dinner.detail == "Mar 14 · Ana, Ben, and Chloe")
        #expect(dinner.total == "$54.60")
        #expect(dinner.accessibilityLabel == "Dinner, $54.60, March 14, Ana, Ben, and Chloe")
    }

    @Test("A big table is summarized as two names and a count")
    func manyPeople() async {
        let (viewModel, _) = makeViewModel([
            bill("Team", "2026-03-14T12:00:00Z", people: ["Ana", "Ben", "Chloe", "Dev", "Eli"]),
        ])
        await viewModel.reload()
        guard case .loaded(let sections) = viewModel.content else { Issue.record("Expected a loaded list"); return }
        #expect(sections[0].rows[0].detail == "Mar 14 · Ana, Ben, and 3 others")
    }

    @Test("Deleting removes the row and its empty month at once")
    func delete() async {
        let lunch = bill("Lunch", "2026-02-10T12:00:00Z")
        let dinner = bill("Dinner", "2026-03-14T19:00:00Z")
        let (viewModel, repository) = makeViewModel([lunch, dinner])
        await viewModel.reload()

        await viewModel.delete(id: lunch.id)

        guard case .loaded(let sections) = viewModel.content else { Issue.record("Expected a loaded list"); return }
        #expect(sections.map(\.title) == ["March 2026"])
        #expect(await repository.deletedIDs == [lunch.id])

        await viewModel.delete(id: dinner.id)
        #expect(viewModel.content == .empty)
    }

    @Test("A failed delete brings the row back and explains")
    func failedDelete() async {
        let lunch = bill("Lunch", "2026-02-10T12:00:00Z")
        let (viewModel, repository) = makeViewModel([lunch])
        await viewModel.reload()
        await repository.setFailDeleting(true)

        await viewModel.delete(id: lunch.id)

        #expect(viewModel.alertMessage != nil)
        guard case .loaded(let sections) = viewModel.content else { Issue.record("Expected the row back"); return }
        #expect(sections[0].rows.map(\.id) == [lunch.id])

        viewModel.alertDismissed()
        #expect(viewModel.alertMessage == nil)
    }

    @Test("A store that can't load shows an error, not an empty list")
    func loadFailure() async {
        let (viewModel, repository) = makeViewModel([])
        await repository.setFailLoading(true)
        await viewModel.reload()
        guard case .failed = viewModel.content else { Issue.record("Expected a failure"); return }
    }

    @Test("Opening hands the full saved bill to the coordinator")
    func open() async {
        let dinner = bill("Dinner", "2026-03-14T19:00:00Z")
        let (viewModel, _) = makeViewModel([dinner])
        var opened: Bill?
        viewModel.onOpen = { opened = $0 }

        await viewModel.open(id: dinner.id)
        #expect(opened == dinner)
    }

    @Test("New split choices are passed on")
    func newSplit() {
        let (viewModel, _) = makeViewModel([])
        var methods: [HistoryViewModel.NewSplitMethod] = []
        viewModel.onNewSplit = { methods.append($0) }
        viewModel.newSplit(.scan)
        viewModel.newSplit(.manual)
        #expect(methods == [.scan, .manual])
    }
}
