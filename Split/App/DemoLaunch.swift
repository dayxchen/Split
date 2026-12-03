#if DEBUG
import Foundation
import SplitKit

/// Debug-only launch arguments that open the app on a given screen with sample data, for
/// screenshots and quick UI checks without scanning a real receipt:
///
///     xcrun simctl launch booted com.example.Split -demo review   # or people, assign, summary, history
///
/// Compiled out of release builds.
enum DemoLaunch {
    enum Screen: String {
        case review
        case people
        case assign
        case summary
        case history
    }

    enum Assignment {
        case none
        /// All but the last item, so the Assign screen shows an unassigned row.
        case partial
        case complete
    }

    static var requestedScreen: Screen? {
        UserDefaults.standard.string(forKey: "demo").flatMap(Screen.init)
    }

    /// A sample receipt run through the real parser, so the demo also exercises it.
    static func sampleReceipt(using parser: ReceiptParser) -> ParsedReceipt {
        parser.parse("""
        THE CORNER DINER
        1428 Elm Street
        (217) 555-0142
        Server: Maria        Table 12
        2 Coffee                  5.00
        Cheeseburger Deluxe      14.50
        Grilled Chicken Club     13.25
        Side Salad                6.75
        Chocolate Milkshake       5.95
        Subtotal                 45.45
        Sales Tax 8.25%           3.75
        Total                    49.20
        Thank you for dining with us!
        """)
    }

    /// Three people, with items assigned so every kind of row appears: shared by everyone,
    /// one person each, and (for `.partial`) one left unassigned.
    static func addSamplePeople(to bill: inout Bill, assignment: Assignment) {
        let ana = Person(name: "Ana Lopez", color: .blue)
        let ben = Person(name: "Ben", color: .orange)
        let chloe = Person(name: "Chloe Kim", color: .green)
        bill.people = [ana, ben, chloe]
        guard assignment != .none else { return }

        var owners: [[Person]] = [[ana, ben, chloe], [ben], [ana], [chloe]]
        if assignment == .complete {
            owners.append([ana, chloe])
        }
        for (item, people) in zip(bill.items, owners) {
            bill.setAssignees(Set(people.map(\.id)), for: item.id)
        }
    }

    /// Money from a string, never from a `Double` literal (`2.32` as a Double isn't exact).
    private static func money(_ text: String) -> Decimal {
        Money.parse(text)!
    }

    /// A few saved splits across two months, for the History screen.
    static func sampleHistory(using parser: ReceiptParser) -> [Bill] {
        let day: TimeInterval = 24 * 60 * 60
        let now = Date()

        var diner = sampleReceipt(using: parser).makeBill(title: "The Corner Diner", date: now.addingTimeInterval(-2 * day))
        addSamplePeople(to: &diner, assignment: .complete)

        let tacoItems = [
            LineItem(name: "Tacos al Pastor", quantity: 3, price: 12),
            LineItem(name: "Guacamole", price: 9),
            LineItem(name: "Horchata", quantity: 2, price: 8),
        ]
        let sam = Person(name: "Sam", color: .purple)
        let priya = Person(name: "Priya", color: .pink)
        let tacos = Bill(
            title: "Taqueria Lupita",
            createdAt: now.addingTimeInterval(-9 * day),
            items: tacoItems,
            people: [sam, priya],
            assignments: Dictionary(uniqueKeysWithValues: tacoItems.map { ($0.id, [sam.id, priya.id]) }),
            tax: money("2.32"),
            tip: .percent(20)
        )

        let team = ["Ana Lopez", "Ben", "Chloe Kim", "Dev", "Eli"].enumerated().map { index, name in
            Person(name: name, color: PersonColor.allCases[index])
        }
        let pizza = LineItem(name: "Team Pizza Night", price: money("86.50"))
        let lunch = Bill(
            title: "Team Lunch",
            createdAt: now.addingTimeInterval(-40 * day),
            items: [pizza],
            people: team,
            assignments: [pizza.id: Set(team.map(\.id))],
            tax: money("7.14"),
            tip: .amount(15)
        )
        return [diner, tacos, lunch]
    }
}
#endif
