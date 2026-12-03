import Combine
import Foundation
import SplitKit

/// Reads receipt photos: OCR, then rebuild the printed lines, then parse. Shows progress,
/// and a friendly explanation with a way forward when it doesn't work.
@MainActor
final class ScanViewModel {
    enum Failure: Equatable {
        /// Vision found no text at all: blurry, dark, or not a receipt.
        case noText
        /// There was text, but no line with a price.
        case noItems
        /// Vision itself failed.
        case unreadable

        var title: String {
            switch self {
            case .noText: String(localized: "No text found")
            case .noItems: String(localized: "No items found")
            case .unreadable: String(localized: "Couldn't read the photo")
            }
        }

        var message: String {
            switch self {
            case .noText:
                String(localized: "Try again in good light, with the whole receipt flat and in frame.")
            case .noItems:
                String(localized: "The receipt was readable, but no prices were found on it. Try a sharper photo, or enter the items yourself.")
            case .unreadable:
                String(localized: "Something went wrong while reading the photo. Please try again.")
            }
        }
    }

    enum State: Equatable {
        case idle
        case reading(pageCount: Int)
        case failed(Failure)
    }

    @Published private(set) var state: State = .idle

    /// Called with the parsed receipt when reading succeeds. Set by the scan flow.
    var onReceipt: ((ParsedReceipt) -> Void)?
    var onRetry: (() -> Void)?
    var onEnterManually: (() -> Void)?

    private let recognizer: any TextRecognizing
    private let parser: ReceiptParser
    private var readTask: Task<Void, Never>?

    init(recognizer: any TextRecognizing, parser: ReceiptParser) {
        self.recognizer = recognizer
        self.parser = parser
    }

    /// Starts reading, replacing any read in progress.
    func read(_ images: [ReceiptImage]) {
        readTask?.cancel()
        readTask = Task { await performRead(images) }
    }

    /// Reads and waits until done. `read(_:)` is for the UI; tests await this.
    func performRead(_ images: [ReceiptImage]) async {
        state = .reading(pageCount: images.count)
        do {
            // Pages in order, so a receipt photographed in parts reads top to bottom.
            var lines: [String] = []
            for image in images {
                let fragments = try await recognizer.recognizeText(in: image)
                lines += TextLineAssembler.lines(from: fragments)
            }
            try Task.checkCancellation()

            let receipt = parser.parse(lines: lines)
            if lines.isEmpty {
                state = .failed(.noText)
            } else if receipt.items.isEmpty {
                state = .failed(.noItems)
            } else {
                state = .idle
                onReceipt?(receipt)
            }
        } catch is CancellationError {
            // The user left the screen; nobody is waiting for a result.
        } catch {
            state = .failed(.unreadable)
        }
    }

    func cancel() {
        readTask?.cancel()
        readTask = nil
    }

    func retryTapped() {
        onRetry?()
    }

    func enterManuallyTapped() {
        onEnterManually?()
    }
}
