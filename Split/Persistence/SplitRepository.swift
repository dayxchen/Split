import CoreData
import Foundation
import SplitKit

/// A saved split as the history list shows it.
struct SplitSummary: Hashable, Identifiable, Sendable {
    let id: UUID
    let title: String
    let createdAt: Date
    let total: Decimal
    let people: [Person]
}

enum RepositoryError: Error {
    /// The store couldn't be opened at launch.
    case unavailable
}

/// Saved splits. A protocol so view models are tested with an in-memory fake, and so
/// Core Data could be swapped out without touching a screen.
///
/// Everything going in and out is a `Sendable` value type; managed objects never leave
/// the persistence layer.
protocol SplitRepository: Sendable {
    /// Newest first.
    func summaries() async throws -> [SplitSummary]
    func bill(id: UUID) async throws -> Bill?
    /// Inserts the bill, or replaces the saved one with the same ID.
    func save(_ bill: Bill) async throws
    func delete(id: UUID) async throws
}

final class CoreDataSplitRepository: SplitRepository {
    private let stack: CoreDataStack

    init(stack: CoreDataStack) {
        self.stack = stack
    }

    func summaries() async throws -> [SplitSummary] {
        let context = try makeContext()
        return try await context.perform {
            let request = SplitRecord.fetchRequest()
            request.sortDescriptors = [NSSortDescriptor(key: #keyPath(SplitRecord.createdAt), ascending: false)]
            // Each row shows its people; fetch them in the same trip instead of one
            // fault per row.
            request.relationshipKeyPathsForPrefetching = [#keyPath(SplitRecord.people)]
            return try context.fetch(request).map(\.summary)
        }
    }

    func bill(id: UUID) async throws -> Bill? {
        let context = try makeContext()
        return try await context.perform {
            try SplitRecord.find(id: id, in: context)?.bill
        }
    }

    func save(_ bill: Bill) async throws {
        let context = try makeContext()
        try await context.perform {
            let record = try SplitRecord.find(id: bill.id, in: context) ?? SplitRecord(context: context)
            record.update(from: bill, in: context)
            try context.save()
        }
    }

    func delete(id: UUID) async throws {
        let context = try makeContext()
        try await context.perform {
            guard let record = try SplitRecord.find(id: id, in: context) else { return }
            context.delete(record)   // items and people go with it (cascade)
            try context.save()
        }
    }

    private func makeContext() throws -> NSManagedObjectContext {
        guard stack.isAvailable else { throw RepositoryError.unavailable }
        return stack.makeBackgroundContext()
    }
}
