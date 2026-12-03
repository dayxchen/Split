import Foundation
import Testing
@testable import SplitKit

@Suite("TextLineAssembler")
struct TextLineAssemblerTests {
    /// A box on a 0...1 page. `row` picks the line (each line is 0.04 tall), `dy` nudges it
    /// up or down to simulate tilt.
    private func box(_ text: String, row: Int, x: Double, width: Double = 0.2, dy: Double = 0) -> TextFragment {
        TextFragment(text: text, bounds: CGRect(x: x, y: 0.1 + Double(row) * 0.05 + dy, width: width, height: 0.04))
    }

    @Test("Joins a name and a price that Vision returned as separate boxes")
    func joinsColumns() {
        let lines = TextLineAssembler.lines(from: [
            box("12.50", row: 0, x: 0.75),
            box("Burger", row: 0, x: 0.05),
            box("4.00", row: 1, x: 0.75),
            box("Fries", row: 1, x: 0.05),
        ])
        #expect(lines == ["Burger 12.50", "Fries 4.00"])
    }

    @Test("Reads rows top to bottom whatever order the boxes arrive in")
    func ordersRows() {
        let lines = TextLineAssembler.lines(from: [
            box("Total", row: 2, x: 0.05),
            box("Corner Diner", row: 0, x: 0.3, width: 0.4),
            box("Tea 3.00", row: 1, x: 0.05, width: 0.9),
        ])
        #expect(lines == ["Corner Diner", "Tea 3.00", "Total"])
    }

    @Test("Keeps a tilted row together without merging it with its neighbors")
    func tiltedReceipt() {
        // Each row's price sits 0.015 lower than its name: about a third of a line.
        let lines = TextLineAssembler.lines(from: [
            box("Soup", row: 0, x: 0.05),
            box("6.00", row: 0, x: 0.75, dy: 0.015),
            box("Salad", row: 1, x: 0.05),
            box("8.00", row: 1, x: 0.75, dy: 0.015),
            box("Cake", row: 2, x: 0.05),
            box("5.00", row: 2, x: 0.75, dy: 0.015),
        ])
        #expect(lines == ["Soup 6.00", "Salad 8.00", "Cake 5.00"])
    }

    @Test("Joins three columns: quantity, name and price")
    func threeColumns() {
        let lines = TextLineAssembler.lines(from: [
            box("Coffee", row: 0, x: 0.15),
            box("2", row: 0, x: 0.02, width: 0.05),
            box("5.00", row: 0, x: 0.8),
        ])
        #expect(lines == ["2 Coffee 5.00"])
    }

    @Test("Ignores empty boxes and returns nothing for no text")
    func emptyInput() {
        #expect(TextLineAssembler.lines(from: []).isEmpty)
        #expect(TextLineAssembler.lines(from: [box("  ", row: 0, x: 0.1)]).isEmpty)
    }

    @Test("Assembled lines parse like a typed receipt")
    func feedsParser() {
        let fragments = [
            box("THE CORNER DINER", row: 0, x: 0.25, width: 0.5),
            box("Cheeseburger", row: 1, x: 0.05), box("14.50", row: 1, x: 0.75),
            box("Side Salad", row: 2, x: 0.05), box("6.75", row: 2, x: 0.75),
            box("Subtotal", row: 3, x: 0.05), box("21.25", row: 3, x: 0.75),
            box("Tax", row: 4, x: 0.05), box("1.75", row: 4, x: 0.75),
            box("Total", row: 5, x: 0.05), box("23.00", row: 5, x: 0.75),
        ]
        let receipt = ReceiptParser().parse(lines: TextLineAssembler.lines(from: fragments))

        #expect(receipt.items.map(\.name) == ["Cheeseburger", "Side Salad"])
        #expect(receipt.subtotal == Decimal(string: "21.25"))
        #expect(receipt.tax == Decimal(string: "1.75"))
        #expect(receipt.total == Decimal(string: "23.00"))
    }
}
