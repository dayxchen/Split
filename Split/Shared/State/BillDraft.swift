import Combine
import Foundation
import SplitKit

/// The bill being worked on, shared by every screen in the split flow.
///
/// `Bill` is a value type, so this is the one reference that all the flow's view models
/// hold. When Review deletes an item, Assign and Summary see it at once through `$bill`.
/// Changes go through `update(_:)`, so there's a single point where the bill mutates.
@MainActor
final class BillDraft {
    @Published private(set) var bill: Bill

    init(bill: Bill) {
        self.bill = bill
    }

    func update(_ change: (inout Bill) -> Void) {
        var copy = bill
        change(&copy)
        guard copy != bill else { return }
        bill = copy
    }
}
