#if DEBUG
import Foundation
import SplitKit

/// Debug-only launch arguments that open the app on a given screen with sample data, for
/// screenshots and quick UI checks without scanning a real receipt:
///
///     xcrun simctl launch booted com.example.Split -demo review
///
/// Compiled out of release builds.
enum DemoLaunch {
    enum Screen: String {
        case review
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
}
#endif
