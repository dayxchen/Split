import Foundation

/// One line on a receipt.
public struct LineItem: Identifiable, Hashable, Sendable {
    public let id: UUID
    public var name: String
    /// How many units the line covers (`2 x Beer`). Informational only.
    public var quantity: Int
    /// The price of the whole line, quantity already included. Negative for discounts.
    public var price: Decimal

    public init(id: UUID = UUID(), name: String, quantity: Int = 1, price: Decimal) {
        self.id = id
        self.name = name
        self.quantity = quantity
        self.price = price
    }
}
