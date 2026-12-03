import Foundation
import Testing
@testable import Split

@Suite("MoneyFormatter")
struct MoneyFormatterTests {
    let us = MoneyFormatter.unitedStates
    let germany = MoneyFormatter(locale: Locale(identifier: "de_DE"))

    @Test("Formats currency for display")
    func display() {
        #expect(us.string(from: dec("14.5")) == "$14.50")
        #expect(us.string(from: dec("-4")) == "-$4.00")
        #expect(us.string(from: dec("1234.5")) == "$1,234.50")
    }

    @Test("Formats editing text without symbol or grouping")
    func editing() {
        #expect(us.editingString(from: dec("1234.5")) == "1234.50")
        #expect(germany.editingString(from: dec("14.5")) == "14,50")
    }

    @Test("Formats percentages")
    func percent() {
        #expect(us.percentString(18) == "18%")
        #expect(us.percentString(dec("17.5")) == "17.5%")
    }

    @Test("Parses what users type", arguments: [
        ("14.5", "14.50"), ("$14.50", "14.50"), ("1,234.50", "1234.50"), ("-5", "-5.00"), (" 3 ", "3.00"),
        ("2.345", "2.35"),
    ])
    func parseValid(text: String, expected: String) {
        #expect(us.amount(from: text) == dec(expected))
    }

    @Test("Rejects input that isn't an amount", arguments: ["", "   ", "abc", "12abc", "$", "--"])
    func parseInvalid(text: String) {
        #expect(us.amount(from: text) == nil)
    }

    @Test("Parses with the locale's decimal separator")
    func parseGerman() {
        #expect(germany.amount(from: "14,50") == dec("14.50"))
        #expect(germany.amount(from: "1.234,50") == dec("1234.50"))
    }

    @Test("Parses percentages, rejecting negatives")
    func parsePercent() {
        #expect(us.percent(from: "18") == 18)
        #expect(us.percent(from: "17.5%") == dec("17.5"))
        #expect(us.percent(from: "-5") == nil)
    }
}
