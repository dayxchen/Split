import Combine
import Foundation
import SplitKit

/// Drives the home screen: saved splits grouped by month, newest first.
@MainActor
final class HistoryViewModel {
    /// How the user wants to enter the receipt.
    enum NewSplitMethod {
        case scan
        case photo
        case manual
    }

    struct Row: Hashable, Identifiable {
        let id: UUID
        let title: String
        /// "Mar 14 · Ana, Ben and Chloe"
        let detail: String
        let total: String
        let accessibilityLabel: String
    }

    struct Section: Hashable, Identifiable {
        /// "2026-03": stable while rows come and go.
        let id: String
        /// "March 2026"
        let title: String
        var rows: [Row]
    }

    enum Content: Equatable {
        case loading
        case empty
        case loaded([Section])
        case failed(String)
    }

    @Published private(set) var content: Content = .loading
    /// A problem with a single action (opening or deleting), shown as an alert while the
    /// list stays put.
    @Published private(set) var alertMessage: String?

    var onNewSplit: ((NewSplitMethod) -> Void)?
    /// Called with a saved bill to reopen. Set by the coordinator.
    var onOpen: ((Bill) -> Void)?

    private let repository: any SplitRepository
    private let formatter: MoneyFormatter
    private let calendar: Calendar

    init(repository: any SplitRepository, formatter: MoneyFormatter, calendar: Calendar = .current) {
        self.repository = repository
        self.formatter = formatter
        self.calendar = calendar
    }

    // MARK: - Actions

    /// Loads the list. Keeps showing the current list while reloading, so coming back to
    /// this screen doesn't flash a spinner.
    func reload() async {
        do {
            let summaries = try await repository.summaries()
            content = summaries.isEmpty ? .empty : .loaded(makeSections(from: summaries))
        } catch {
            content = .failed(String(localized: "Your saved splits couldn't be loaded. Restarting the app usually fixes this."))
        }
    }

    /// Removes the row at once, then deletes from the store. If that fails, the row comes
    /// back and an alert explains.
    func delete(id: UUID) async {
        guard case .loaded(var sections) = content else { return }
        for index in sections.indices {
            sections[index].rows.removeAll { $0.id == id }
        }
        sections.removeAll { $0.rows.isEmpty }
        content = sections.isEmpty ? .empty : .loaded(sections)

        do {
            try await repository.delete(id: id)
        } catch {
            alertMessage = String(localized: "The split couldn't be deleted. Please try again.")
            await reload()
        }
    }

    func open(id: UUID) async {
        do {
            if let bill = try await repository.bill(id: id) {
                onOpen?(bill)
            } else {
                // Deleted elsewhere since the list loaded.
                await reload()
            }
        } catch {
            alertMessage = String(localized: "The split couldn't be opened. Please try again.")
        }
    }

    func newSplit(_ method: NewSplitMethod) {
        onNewSplit?(method)
    }

    func alertDismissed() {
        alertMessage = nil
    }

    // MARK: - Content

    private func makeSections(from summaries: [SplitSummary]) -> [Section] {
        let monthTitle = Date.FormatStyle(calendar: calendar).month(.wide).year().locale(formatter.locale)
        let dayText = Date.FormatStyle(calendar: calendar).month(.abbreviated).day().locale(formatter.locale)
        let spokenDay = Date.FormatStyle(calendar: calendar).month(.wide).day().locale(formatter.locale)

        var sections: [Section] = []
        for summary in summaries {
            let month = calendar.dateComponents([.year, .month], from: summary.createdAt)
            let key = String(format: "%04d-%02d", month.year ?? 0, month.month ?? 0)

            let names = peopleText(summary.people)
            let total = formatter.string(from: summary.total)
            let day = summary.createdAt.formatted(dayText)
            let row = Row(
                id: summary.id,
                title: summary.title,
                detail: names.isEmpty ? day : "\(day) · \(names)",
                total: total,
                accessibilityLabel: [summary.title, total, summary.createdAt.formatted(spokenDay), names]
                    .filter { !$0.isEmpty }
                    .joined(separator: ", ")
            )

            if sections.last?.id == key {
                sections[sections.count - 1].rows.append(row)
            } else {
                sections.append(Section(id: key, title: summary.createdAt.formatted(monthTitle), rows: [row]))
            }
        }
        return sections
    }

    /// "Ana, Ben and Chloe", or "Ana, Ben and 3 others" for a big table.
    private func peopleText(_ people: [Person]) -> String {
        var names = people.map(\.name)
        if names.count > 3 {
            let others = String(inflecting: "^[\(names.count - 2) other](inflect: true)")
            names = Array(names.prefix(2)) + [others]
        }
        return names.formatted(.list(type: .and).locale(formatter.locale))
    }
}
