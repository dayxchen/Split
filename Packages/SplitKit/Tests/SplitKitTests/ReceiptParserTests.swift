import Foundation
import Testing
@testable import SplitKit

@Suite("ReceiptParser – sample receipts")
struct ReceiptParserFixtureTests {
    let parser = ReceiptParser()

    private func parseFixture(_ name: String) throws -> ParsedReceipt {
        let url = try #require(
            Bundle.module.url(forResource: name, withExtension: "txt", subdirectory: "Fixtures"),
            "Missing fixture \(name).txt"
        )
        return parser.parse(try String(contentsOf: url, encoding: .utf8))
    }

    private func item(_ name: String, _ price: String, quantity: Int = 1) -> ParsedItem {
        ParsedItem(name: name, quantity: quantity, price: dec(price))
    }

    @Test("Clean diner receipt: header junk skipped, quantities read")
    func cleanDiner() throws {
        let receipt = try parseFixture("clean_diner")

        #expect(receipt == ParsedReceipt(
            merchantName: "The Corner Diner",
            items: [
                item("Coffee", "5.00", quantity: 2),
                item("Cheeseburger Deluxe", "14.50"),
                item("Grilled Chicken Club", "13.25"),
                item("Side Salad", "6.75"),
                item("Chocolate Milkshake", "5.95"),
            ],
            subtotal: dec("45.45"),
            tax: dec("3.75"),
            total: dec("49.20")
        ))
        #expect(receipt.itemsMatchSubtotal)
    }

    @Test("Messy OCR: misread digits, dot leaders, comma decimals and tax flags are fixed")
    func messyOCR() throws {
        let receipt = try parseFixture("messy_ocr")

        #expect(receipt == ParsedReceipt(
            merchantName: "Blue Harbor Grill",
            items: [
                item("Fish Tacos", "12.50"),
                item("Clam Chowder", "8.75"),
                item("BBQ Wings", "11.00"),
                item("Iced Tea", "3.25"),
                item("Key Lime Pie", "6.50"),
            ],
            subtotal: dec("42.00"),
            tax: dec("3.47"),
            total: dec("45.47")
        ))
        #expect(receipt.itemsMatchSubtotal)
    }

    @Test("Column layout: names and prices read as separate blocks are paired back up")
    func splitColumns() throws {
        let receipt = try parseFixture("split_columns")

        #expect(receipt == ParsedReceipt(
            merchantName: "Sakura Ramen House",
            items: [
                item("Tonkotsu Ramen", "16.00"),
                item("Spicy Miso Ramen", "15.50"),
                item("Gyoza (6 pc)", "8.00"),
                item("Edamame", "5.50"),
                item("Sapporo Draft", "7.00"),
            ],
            subtotal: dec("52.00"),
            tax: dec("4.49"),
            total: dec("56.49")
        ))
    }

    @Test("Quantities, modifiers and discounts; cash and change after the total are ignored")
    func quantitiesAndDiscounts() throws {
        let receipt = try parseFixture("quantities_discount")

        #expect(receipt == ParsedReceipt(
            merchantName: "Taqueria El Sol",
            items: [
                item("Carnitas Taco", "9.00", quantity: 2),
                item("Horchata", "10.50", quantity: 3),
                item("Chips & Guac", "7.25"),
                item("Quesadilla", "8.75"),
                item("Add Steak", "3.00"),
                item("Beer", "12.00", quantity: 2),
                item("Happy Hour Discount", "-4.00"),
                item("Coupon SAVE5", "-5.00"),
            ],
            subtotal: dec("41.50"),
            tax: dec("3.42"),
            total: dec("44.92")
        ))
        #expect(receipt.itemsMatchSubtotal)
    }

    @Test("Bar tab: printed tip read, suggested-tip table and card slip ignored")
    func barTabWithTip() throws {
        let receipt = try parseFixture("bar_tab_tip")

        #expect(receipt == ParsedReceipt(
            merchantName: "The Copper Tap",
            items: [
                item("Hazy IPA", "8.00"),
                item("Hazy IPA", "8.00"),
                item("Old Fashioned", "13.00"),
                item("Truffle Fries", "9.00"),
                item("Nachos Supreme", "14.00"),
            ],
            subtotal: dec("52.00"),
            tax: dec("4.68"),
            tip: dec("11.32"),
            total: dec("68.00")
        ))
    }

    @Test("Several taxes are added up; service charge counts as tip; header noise skipped")
    func multipleTaxes() throws {
        let receipt = try parseFixture("multi_tax_junk")

        #expect(receipt == ParsedReceipt(
            merchantName: "Lucky Dragon",
            items: [
                item("Hot & Sour Soup", "12.95"),
                item("General Tso Chicken", "18.50"),
                item("Spring Rolls", "9.90", quantity: 2),
                item("Beef Chow Fun", "17.25"),
                item("Vegetable Fried Rice", "14.95"),
                item("Jasmine Tea", "12.50", quantity: 5),
            ],
            subtotal: dec("86.05"),
            tax: dec("5.63"),
            tip: dec("12.91"),
            total: dec("104.59")
        ))
    }

    @Test("Every sample's parsed amounts add up to its printed total", arguments: [
        "clean_diner", "messy_ocr", "split_columns", "quantities_discount", "bar_tab_tip", "multi_tax_junk",
    ])
    func amountsReconcile(fixture: String) throws {
        let receipt = try parseFixture(fixture)
        let computed = receipt.itemsSubtotal + (receipt.tax ?? 0) + (receipt.tip ?? 0)
        #expect(computed == receipt.total)
    }
}

@Suite("ReceiptParser – edge cases")
struct ReceiptParserEdgeCaseTests {
    let parser = ReceiptParser()

    @Test("Empty or price-less text gives an empty receipt")
    func noItems() {
        #expect(parser.parse("").isEmpty)
        #expect(parser.parse("Just a photo of my cat\nNo numbers here").isEmpty)
    }

    @Test("A single item line is enough")
    func singleLine() {
        let receipt = parser.parse("Latte 4.75")
        #expect(receipt.items == [ParsedItem(name: "Latte", price: dec("4.75"))])
        #expect(receipt.total == nil)
    }

    @Test("Items listed below the total are ignored")
    func itemsAfterTotalIgnored() {
        let receipt = parser.parse("""
        Burger 10.00
        Total 10.00
        Loyalty Points 25.00
        """)
        #expect(receipt.items.map(\.name) == ["Burger"])
    }

    @Test("$0.00 modifier lines are skipped")
    func zeroPriceSkipped() {
        let receipt = parser.parse("""
        Burger 12.00
        No Onions 0.00
        """)
        #expect(receipt.items.map(\.name) == ["Burger"])
    }

    @Test("A lone percentage line is a real charge, not a tip guide")
    func autoGratuity() {
        let receipt = parser.parse("""
        Pasta 40.00
        18% Service Charge 7.20
        Total 47.20
        """)
        #expect(receipt.tip == dec("7.20"))
    }

    @Test("Mismatched subtotal is flagged")
    func mismatchedSubtotal() {
        let receipt = parser.parse("""
        Burger 12.00
        Fries 4.00
        Subtotal 20.00
        """)
        #expect(!receipt.itemsMatchSubtotal)
        #expect(receipt.itemsSubtotal == dec("16.00"))
    }

    @Test("Word boundaries keep food names from matching keywords", arguments: [
        "Vegetable Soup 6.00", "Tipsy Margarita 11.00", "Cashew Chicken 14.00", "Totally Vegan Bowl 13.00",
    ])
    func keywordLookalikes(line: String) {
        #expect(parser.parse(line).items.count == 1)
    }

    @Test("makeBill carries items, tax and printed tip over")
    func makeBill() {
        let receipt = ParsedReceipt(
            merchantName: "Cafe",
            items: [ParsedItem(name: "Tea", quantity: 2, price: dec("6.00"))],
            tax: dec("0.50"),
            tip: dec("1.00")
        )
        let bill = receipt.makeBill()
        #expect(bill.title == "Cafe")
        #expect(bill.items.map(\.name) == ["Tea"])
        #expect(bill.items.first?.quantity == 2)
        #expect(bill.tax == dec("0.50"))
        #expect(bill.tip == .amount(dec("1.00")))
    }
}

@Suite("Parser building blocks")
struct ParserComponentTests {
    @Test("Normalizer fixes common OCR price errors", arguments: [
        ("FISH TACOS 12.5O", "FISH TACOS 12.50"),
        ("CLAM CHOWDER S8.75", "CLAM CHOWDER $8.75"),
        ("BBQ WINGS..........11,00", "BBQ WINGS 11.00"),
        ("ICED TEA   3 .25", "ICED TEA 3.25"),
        ("KEY LIME PIE 6.50 T", "KEY LIME PIE 6.50"),
        ("Total 1,234.50", "Total 1,234.50"),
        ("SOUP OF THE DAY", "SOUP OF THE DAY"),
    ])
    func normalizer(raw: String, expected: String) {
        #expect(ReceiptTextNormalizer.normalize(raw) == expected)
    }

    @Test("Price matcher reads trailing amounts", arguments: [
        ("Burger 14.50", "Burger", "14.50"),
        ("Burger $14.50", "Burger", "14.50"),
        ("Total: $1,234.50", "Total", "1234.50"),
        ("Discount -4.00", "Discount", "-4.00"),
        ("Coupon (5.00)", "Coupon", "-5.00"),
        ("Refund 3.00-", "Refund", "-3.00"),
        ("$16.00", "", "16.00"),
    ])
    func priceMatcher(line: String, label: String, amount: String) throws {
        let match = try #require(PriceMatcher.match(line))
        #expect(match.label == label)
        #expect(match.amount == dec(amount))
    }

    @Test("Price matcher rejects lines that don't end in a price", arguments: [
        "Table 12", "Tax 8.875%", "(217) 555-0142", "TEL 555.867.5309", "Guests: 3", "12/01/2026", "7:42 PM",
    ])
    func priceMatcherRejects(line: String) {
        #expect(PriceMatcher.match(line) == nil)
    }

    @Test("Noise lines are recognized", arguments: [
        "1428 Elm Street", "Springfield, IL 62704", "Vancouver, BC V6K 2H2", "(217) 555-0142",
        "Server: Maria Table 12", "12/01/2026 7:42 PM", "Thank you for dining with us!",
        "VISA ************4417", "Signature ______", "Qty Item Amount", "- no onions", "*********",
        "www.example.com", "Order No. 55821",
    ])
    func noise(line: String) {
        #expect(ReceiptLineClassifier.isNoise(line))
    }

    @Test("Item names aren't treated as noise", arguments: [
        "Cheeseburger Deluxe", "Gyoza (6 pc)", "Vegetable Fried Rice", "Philly Cheese Steak", "Subtotal",
    ])
    func notNoise(line: String) {
        #expect(!ReceiptLineClassifier.isNoise(line))
    }

    @Test("Priced labels are classified", arguments: [
        ("Subtotal", ReceiptLineKind.subtotal), ("SUB-TOTAL", .subtotal), ("SUBTTL", .subtotal),
        ("Sales Tax 8.25%", .tax), ("GST 5%", .tax), ("Total Tax", .tax),
        ("Total", .total), ("Amount Due", .total), ("Total w/ Tip", .total),
        ("Tip", .tip), ("Gratuity 18%", .tip), ("Service Charge", .tip),
        ("Happy Hour Discount", .discount), ("Coupon SAVE5", .discount),
        ("VISA", .ignored), ("Change", .ignored), ("Cash", .ignored),
        ("Burger", .item),
    ])
    func classify(label: String, kind: ReceiptLineKind) {
        #expect(ReceiptLineClassifier.kind(ofPricedLabel: label) == kind)
    }

    @Test("Item names are cleaned and quantities extracted", arguments: [
        ("2 x Carnitas Taco", "Carnitas Taco", 2),
        ("3 @ 3.50 Horchata", "Horchata", 3),
        ("Beer x2", "Beer", 2),
        ("+ Add Steak", "Add Steak", 1),
        ("1   HOT & SOUR SOUP", "Hot & Sour Soup", 1),
        ("BBQ WINGS", "BBQ Wings", 1),
        ("Burger", "Burger", 1),
    ])
    func nameCleaner(label: String, name: String, quantity: Int) {
        let cleaned = ItemNameCleaner.clean(label)
        #expect(cleaned.name == name)
        #expect(cleaned.quantity == quantity)
    }
}
