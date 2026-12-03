import Foundation

/// An item found on a receipt, before the user reviews it.
public struct ParsedItem: Hashable, Sendable {
    public var name: String
    public var quantity: Int
    public var price: Decimal

    public init(name: String, quantity: Int = 1, price: Decimal) {
        self.name = name
        self.quantity = quantity
        self.price = price
    }
}

/// What the parser could read from a receipt. Everything except `items` is optional,
/// because real receipts leave things out and OCR misses things.
public struct ParsedReceipt: Hashable, Sendable {
    public var merchantName: String?
    public var items: [ParsedItem]
    public var subtotal: Decimal?
    public var tax: Decimal?
    public var tip: Decimal?
    public var total: Decimal?

    public init(
        merchantName: String? = nil,
        items: [ParsedItem] = [],
        subtotal: Decimal? = nil,
        tax: Decimal? = nil,
        tip: Decimal? = nil,
        total: Decimal? = nil
    ) {
        self.merchantName = merchantName
        self.items = items
        self.subtotal = subtotal
        self.tax = tax
        self.tip = tip
        self.total = total
    }

    public var isEmpty: Bool { items.isEmpty }

    /// Sum of the parsed item prices.
    public var itemsSubtotal: Decimal { items.map(\.price).sum() }

    /// `false` when the receipt prints a subtotal that the parsed items don't add up to,
    /// usually because a line was misread or missed. The review screen uses this to warn.
    public var itemsMatchSubtotal: Bool {
        guard let subtotal else { return true }
        return itemsSubtotal == subtotal
    }

    /// Turns the parsed result into a `Bill` ready for review.
    public func makeBill(title fallbackTitle: String = "", date: Date = Date()) -> Bill {
        Bill(
            title: merchantName ?? fallbackTitle,
            createdAt: date,
            items: items.map { LineItem(name: $0.name, quantity: $0.quantity, price: $0.price) },
            tax: tax ?? 0,
            tip: tip.map(TipRule.amount) ?? .noTip
        )
    }
}
