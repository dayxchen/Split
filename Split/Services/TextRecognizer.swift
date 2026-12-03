import ImageIO
import SplitKit
import UIKit
import Vision

/// An image to read, with the orientation needed to read it upright.
struct ReceiptImage: Sendable {
    let cgImage: CGImage
    let orientation: CGImagePropertyOrientation

    /// `nil` for images with no bitmap behind them (rare: CIImage-backed images).
    init?(_ image: UIImage) {
        guard let cgImage = image.cgImage else { return nil }
        self.cgImage = cgImage
        self.orientation = CGImagePropertyOrientation(image.imageOrientation)
    }

    init(cgImage: CGImage, orientation: CGImagePropertyOrientation = .up) {
        self.cgImage = cgImage
        self.orientation = orientation
    }
}

/// Finds text in an image. A protocol, so the scan screen can be tested with canned text
/// and no Vision.
protocol TextRecognizing: Sendable {
    func recognizeText(in image: ReceiptImage) async throws -> [TextFragment]
}

/// Reads text with Vision's `VNRecognizeTextRequest`, entirely on the device.
struct VisionTextRecognizer: TextRecognizing {
    /// `@concurrent` runs this on a background thread whoever calls it. Recognition takes
    /// a second or more, and running it on the main actor would freeze the UI.
    @concurrent
    func recognizeText(in image: ReceiptImage) async throws -> [TextFragment] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        // Language correction "fixes" receipt abbreviations like "CHKN SNDWCH" into the
        // wrong words, and it gains nothing on prices, so it's off.
        request.usesLanguageCorrection = false

        let handler = VNImageRequestHandler(cgImage: image.cgImage, orientation: image.orientation)
        try handler.perform([request])
        try Task.checkCancellation()

        return (request.results ?? []).compactMap { observation in
            guard let candidate = observation.topCandidates(1).first else { return nil }
            // Vision's boxes start at the bottom-left; flip to top-left reading order.
            let box = observation.boundingBox
            return TextFragment(
                text: candidate.string,
                bounds: CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height)
            )
        }
    }
}

extension CGImagePropertyOrientation {
    init(_ orientation: UIImage.Orientation) {
        self = switch orientation {
        case .up: .up
        case .down: .down
        case .left: .left
        case .right: .right
        case .upMirrored: .upMirrored
        case .downMirrored: .downMirrored
        case .leftMirrored: .leftMirrored
        case .rightMirrored: .rightMirrored
        @unknown default: .up
        }
    }
}
