import Foundation

/// What a priced receipt line represents.
enum ReceiptLineKind: Hashable {
    case item
    case discount
    case subtotal
    case tax
    case tip
    case total
    /// Payments, change, card details and other non-item lines.
    case ignored
}

/// Decides what a line means using keyword and pattern rules.
///
/// Every pattern uses word boundaries (`\b`), so "Vegetable Soup" doesn't hit `table`,
/// "Tipsy Margarita" doesn't hit `tip` and "Cashew Chicken" doesn't hit `cash`.
///
/// The patterns are compiled once and cached as statics. `Regex` isn't marked `Sendable`,
/// so Swift 6 requires `nonisolated(unsafe)` on them; that's safe here because they are
/// immutable `let`s that are only ever read. The same applies in `PriceMatcher` and
/// `ItemNameCleaner`.
enum ReceiptLineClassifier {
    // Order matters in `kind(ofPricedLabel:)`: "Total Tax" is tax, "Total w/ Tip" is a total.
    private nonisolated(unsafe) static let subtotal = /\bsub[\s-]*to?ta?l\b/.ignoresCase()
    private nonisolated(unsafe) static let tax = /\b(?:tax|hst|gst|pst|qst|vat)\b/.ignoresCase()
    private nonisolated(unsafe) static let total = /\b(?:to?ta?l|amount\s+due|balance\s+due)\b/.ignoresCase()
    private nonisolated(unsafe) static let tip = /\b(?:tip|gratuity|service\s+charge|svc\s*chg)\b/.ignoresCase()
    private nonisolated(unsafe) static let discount = /\b(?:discount|disc|coupon|promo|comp|voucher)\b/.ignoresCase()

    private nonisolated(unsafe) static let payment = /\b(?:cash|change|visa|master\s*card|amex|american\s+express|discover|debit|credit|card|tender(?:ed)?|payment|paid|balance|auth(?:orization)?|approval|approved|ref(?:erence)?|acct|account|contactless)\b/.ignoresCase()

    private nonisolated(unsafe) static let chatter = /thank|\bvisit\b|www\.|https?:|\b[\w-]+\.(?:com|net|org|co|io|example)\b|\bserver\b|\btable\b|\bguests?\b|\bcovers?\b|\bcheck\s*(?:#|no\b)|\border\s*(?:#|no\b|number)|\bord\s*#|\btrans(?:action)?\b|\breceipt\b|\bcashier\b|\bclerk\b|\bhost\b|\bwelcome\b|\bsurvey\b|\btel\b|\bph(?:one)?\b|\bfax\b|\bsignature\b|\bcopy\b|\bsuggested\b|\bterminal\b|\bstation\b|\bregister\b|\bdine[\s-]*in\b|\btake[\s-]*out\b|\bto\s+go\b|\bhours\b/.ignoresCase()

    private nonisolated(unsafe) static let phone = /(?:\+?1[\s.-]?)?\(?\d{3}\)?[\s.-]?\d{3}[\s.-]\d{4}\b/
    private nonisolated(unsafe) static let date = /\b\d{1,2}[\/-]\d{1,2}[\/-]\d{2,4}\b|\b\d{4}-\d{2}-\d{2}\b|\b(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.?\s+\d{1,2},?\s+\d{4}\b/.ignoresCase()
    private nonisolated(unsafe) static let time = /\b\d{1,2}:\d{2}(?::\d{2})?\s*(?:am|pm)?\b/.ignoresCase()
    private nonisolated(unsafe) static let streetAddress = /^\d+[A-Za-z]?\s+(?:[NSEW]\.?\s+)?[\w.' ]*\b(?:st|street|ave|avenue|rd|road|blvd|boulevard|dr|drive|ln|lane|way|ct|court|pl|place|hwy|highway|pkwy|parkway|sq|square|broadway|suite|ste)\b/.ignoresCase()
    private nonisolated(unsafe) static let usStateZip = /\b[A-Z]{2},?\s+\d{5}(?:-\d{4})?\b/
    private nonisolated(unsafe) static let canadianPostalCode = /\b[A-Z]\d[A-Z]\s?\d[A-Z]\d\b/
    private nonisolated(unsafe) static let modifier = /^[-+*•]\s*\S/
    private nonisolated(unsafe) static let percentPrefix = /^\d{1,2}(?:\.\d+)?\s*%/

    private static let columnHeaderWords: Set<String> = [
        "qty", "quantity", "item", "items", "description", "desc", "price", "amount", "amt", "each",
    ]

    /// Classifies a line that ends in a price, given the text before the price.
    static func kind(ofPricedLabel label: String) -> ReceiptLineKind {
        if label.contains(subtotal) { return .subtotal }
        if label.contains(tax) { return .tax }
        if label.contains(total) { return .total }
        if label.contains(tip) { return .tip }
        if label.contains(payment) || label.contains(chatter) { return .ignored }
        if label.contains(discount) { return .discount }
        return .item
    }

    /// `true` for a line without a price that can't be an item name or a total label:
    /// addresses, phone numbers, dates, "thank you" lines, card details and so on.
    static func isNoise(_ line: String) -> Bool {
        guard line.contains(where: \.isLetter) else { return true }    // "*****", "-----"
        if line.contains("__") { return true }                          // "Signature ______"
        if isColumnHeader(line) { return true }
        if line.contains(modifier) { return true }                       // "- no onions"
        return line.contains(payment)
            || line.contains(chatter)
            || line.contains(phone)
            || line.contains(date)
            || line.contains(time)
            || line.contains(streetAddress)
            || line.contains(usStateZip)
            || line.contains(canadianPostalCode)
    }

    /// `true` for labels like "Total" or "Tax" that are waiting for their amount on a
    /// later line. They should never be read as the merchant's name.
    static func isSummaryLabel(_ line: String) -> Bool {
        let kind = kind(ofPricedLabel: line)
        return kind != .item && kind != .discount
    }

    /// `true` for a line that starts with a percentage, like `18% = $9.36`.
    static func startsWithPercentage(_ line: String) -> Bool {
        line.contains(percentPrefix)
    }

    private static func isColumnHeader(_ line: String) -> Bool {
        let words = line.lowercased()
            .split(whereSeparator: { !$0.isLetter })
            .map(String.init)
        return !words.isEmpty && words.allSatisfy(columnHeaderWords.contains)
    }
}
