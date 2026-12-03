import CoreGraphics
import Foundation
import SplitKit
import Testing
import UIKit
@testable import Split

/// Returns canned text instead of running Vision. Each image's width picks its page, so a
/// multi-page test can tell pages apart.
private struct FakeRecognizer: TextRecognizing {
    var pages: [[TextFragment]] = []
    var error: (any Error)?

    func recognizeText(in image: ReceiptImage) async throws -> [TextFragment] {
        if let error { throw error }
        return pages[image.cgImage.width - 1]
    }
}

private struct VisionFailure: Error {}

/// A blank image whose width is `page`, for `FakeRecognizer`.
private func blankImage(page: Int = 1) -> ReceiptImage {
    let context = CGContext(
        data: nil, width: page, height: 1, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    return ReceiptImage(cgImage: context.makeImage()!)
}

/// Fragments for one row: a label on the left and an optional price on the right.
private func row(_ index: Int, _ label: String, _ price: String? = nil) -> [TextFragment] {
    let y = 0.05 + Double(index) * 0.06
    var fragments = [TextFragment(text: label, bounds: CGRect(x: 0.05, y: y, width: 0.4, height: 0.04))]
    if let price {
        fragments.append(TextFragment(text: price, bounds: CGRect(x: 0.75, y: y, width: 0.2, height: 0.04)))
    }
    return fragments
}

@MainActor
@Suite("ScanViewModel")
struct ScanViewModelTests {
    @Test("A readable receipt is parsed and handed on")
    func success() async throws {
        let page = row(0, "Pasta", "16.00") + row(1, "Wine", "9.50") + row(2, "Total", "25.50")
        let viewModel = ScanViewModel(recognizer: FakeRecognizer(pages: [page]), parser: ReceiptParser())
        var receipt: ParsedReceipt?
        viewModel.onReceipt = { receipt = $0 }

        await viewModel.performRead([blankImage()])

        let parsed = try #require(receipt)
        #expect(parsed.items.map(\.name) == ["Pasta", "Wine"])
        #expect(parsed.total == dec("25.50"))
        #expect(viewModel.state == .idle)
    }

    @Test("Pages are read in order, as one receipt")
    func multiplePages() async throws {
        let first = row(0, "Soup", "7.00")
        let second = row(0, "Bread", "3.00") + row(1, "Total", "10.00")
        let viewModel = ScanViewModel(recognizer: FakeRecognizer(pages: [first, second]), parser: ReceiptParser())
        var receipt: ParsedReceipt?
        viewModel.onReceipt = { receipt = $0 }

        await viewModel.performRead([blankImage(page: 1), blankImage(page: 2)])

        #expect(try #require(receipt).items.map(\.name) == ["Soup", "Bread"])
    }

    @Test("No text at all explains how to take a better photo")
    func noText() async {
        let viewModel = ScanViewModel(recognizer: FakeRecognizer(pages: [[]]), parser: ReceiptParser())
        await viewModel.performRead([blankImage()])
        #expect(viewModel.state == .failed(.noText))
    }

    @Test("No images (none could be loaded) counts as no text")
    func noImages() async {
        let viewModel = ScanViewModel(recognizer: FakeRecognizer(), parser: ReceiptParser())
        await viewModel.performRead([])
        #expect(viewModel.state == .failed(.noText))
    }

    @Test("Text without prices says no items were found")
    func noItems() async {
        let page = row(0, "Thank you for visiting") + row(1, "See you soon")
        let viewModel = ScanViewModel(recognizer: FakeRecognizer(pages: [page]), parser: ReceiptParser())
        var handedOn = false
        viewModel.onReceipt = { _ in handedOn = true }

        await viewModel.performRead([blankImage()])

        #expect(viewModel.state == .failed(.noItems))
        #expect(!handedOn)
    }

    @Test("A Vision error becomes a friendly failure")
    func recognizerError() async {
        let viewModel = ScanViewModel(recognizer: FakeRecognizer(error: VisionFailure()), parser: ReceiptParser())
        await viewModel.performRead([blankImage()])
        #expect(viewModel.state == .failed(.unreadable))
    }

    @Test("Failures offer retry and manual entry")
    func failureActions() {
        var retried = false
        var manual = false
        let viewModel = ScanViewModel(recognizer: FakeRecognizer(), parser: ReceiptParser())
        viewModel.onRetry = { retried = true }
        viewModel.onEnterManually = { manual = true }

        viewModel.retryTapped()
        viewModel.enterManuallyTapped()

        #expect(retried)
        #expect(manual)
        #expect(!ScanViewModel.Failure.noText.message.isEmpty)
    }
}

/// Runs real Vision on a receipt drawn in code: image → OCR → lines → parser. Slower than
/// the unit tests (about a second), but it's the only test that proves the pieces fit:
/// Vision's coordinates, the flip to top-left, the line assembly and the parser.
@Suite("Vision text recognition", .timeLimit(.minutes(1)))
struct VisionTextRecognizerTests {
    @Test("Reads a rendered receipt into items and totals")
    func readsRenderedReceipt() async throws {
        let image = Self.renderReceipt(rows: [
            ("CORNER CAFE", nil),
            ("Latte", "4.50"),
            ("Bagel", "3.25"),
            ("Fruit Cup", "5.00"),
            ("Subtotal", "12.75"),
            ("Tax", "1.05"),
            ("Total", "13.80"),
        ])

        let fragments = try await VisionTextRecognizer().recognizeText(in: image)
        let receipt = ReceiptParser().parse(lines: TextLineAssembler.lines(from: fragments))

        #expect(receipt.items.map(\.name) == ["Latte", "Bagel", "Fruit Cup"])
        #expect(receipt.items.map(\.price) == [dec("4.50"), dec("3.25"), dec("5.00")])
        #expect(receipt.subtotal == dec("12.75"))
        #expect(receipt.tax == dec("1.05"))
        #expect(receipt.total == dec("13.80"))
    }

    /// Draws a receipt like a thermal printer would: names on the left, prices on the
    /// right, so Vision returns them as separate boxes as it does with a real photo.
    private static func renderReceipt(rows: [(String, String?)]) -> ReceiptImage {
        let width = 900.0
        let lineHeight = 70.0
        let size = CGSize(width: width, height: lineHeight * Double(rows.count + 2))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let font = UIFont.monospacedSystemFont(ofSize: 40, weight: .regular)
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.black]

        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            for (index, (label, price)) in rows.enumerated() {
                let y = lineHeight * Double(index + 1)
                (label as NSString).draw(at: CGPoint(x: 60, y: y), withAttributes: attributes)
                if let price {
                    let priceWidth = (price as NSString).size(withAttributes: attributes).width
                    (price as NSString).draw(at: CGPoint(x: width - 60 - priceWidth, y: y), withAttributes: attributes)
                }
            }
        }
        return ReceiptImage(cgImage: image.cgImage!)
    }
}
