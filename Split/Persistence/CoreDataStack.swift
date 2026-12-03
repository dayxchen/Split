import CoreData
import os

/// Loads the Core Data store.
///
/// If the store can't be opened (a full disk, a failed migration), the app keeps running:
/// `isAvailable` is false, the repository throws, and History explains the problem instead
/// of crashing at launch.
final class CoreDataStack: Sendable {
    let container: NSPersistentContainer
    let isAvailable: Bool

    /// Loaded once per process. Loading the same model twice makes Core Data warn that
    /// several entity descriptions claim the same class, which happens in tests that
    /// create many stacks.
    nonisolated(unsafe) private static let model: NSManagedObjectModel = {
        guard let url = Bundle.main.url(forResource: "Split", withExtension: "momd"),
              let model = NSManagedObjectModel(contentsOf: url) else {
            preconditionFailure("Split.momd is missing from the app bundle")
        }
        return model
    }()

    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Split", category: "Persistence")

    /// - Parameter inMemory: For tests and previews. Uses SQLite at `/dev/null`, not
    ///   `NSInMemoryStoreType`, so tests run against the same store type as the app.
    init(inMemory: Bool = false) {
        container = NSPersistentContainer(name: "Split", managedObjectModel: Self.model)
        if inMemory {
            container.persistentStoreDescriptions.first?.url = URL(fileURLWithPath: "/dev/null")
        }
        // Lightweight migration is on by default, so adding an attribute later needs no
        // extra code.
        container.loadPersistentStores { description, error in
            if let error {
                Self.logger.error("Couldn't load store at \(description.url?.path ?? "nil"): \(error)")
            }
        }
        // `loadPersistentStores` runs synchronously unless asked otherwise.
        isAvailable = !container.persistentStoreCoordinator.persistentStores.isEmpty
    }

    /// A fresh background context: saving and fetching never block the main thread.
    func makeBackgroundContext() -> NSManagedObjectContext {
        let context = container.newBackgroundContext()
        context.mergePolicy = NSMergePolicy.mergeByPropertyObjectTrump
        return context
    }
}
