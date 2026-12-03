import Combine
import Foundation
import SplitKit

/// Validates the edit-person sheet: a non-empty name that no one else in the split has,
/// and a color.
@MainActor
final class PersonEditorViewModel {
    let initialName: String
    let colors = PersonColor.allCases

    @Published var name: String
    @Published var color: PersonColor
    @Published private(set) var canSave = false
    /// Why the name can't be saved, when it's a duplicate. Blank names just disable Save.
    @Published private(set) var nameError: String?

    private let onSave: (String, PersonColor) -> Void

    init(person: Person, others: [Person], onSave: @escaping (String, PersonColor) -> Void) {
        self.initialName = person.name
        self.name = person.name
        self.color = person.color
        self.onSave = onSave

        let trimmedName = $name.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        trimmedName
            .map { name in name.isEmpty ? nil : PersonNameRules.error(for: name, among: others, excluding: person.id) }
            .assign(to: &$nameError)
        Publishers.CombineLatest(trimmedName, $nameError)
            .map { name, error in !name.isEmpty && error == nil }
            .assign(to: &$canSave)
    }

    func save() {
        guard canSave else { return }
        onSave(name.trimmingCharacters(in: .whitespacesAndNewlines), color)
    }
}
