import PhotosUI
import UIKit
import VisionKit

/// Gets receipt images from the document camera or the photo library.
///
/// Both pickers report back through delegate callbacks. This wraps them in one `async`
/// call, so the scan flow reads top to bottom:
///
///     guard let images = await picker.pickImages(from: .camera, presentingFrom: nav) else { return }
///
/// `nil` means the user cancelled.
@MainActor
final class ReceiptImagePicker: NSObject {
    enum Source {
        /// VisionKit's document camera: finds the receipt's edges, flattens and crops it,
        /// and boosts contrast, which makes a big difference to OCR. Several pages for a
        /// long receipt.
        case camera
        /// A photo already taken. Needs no permission: the picker runs outside the app and
        /// only hands over what the user picks.
        case photoLibrary
    }

    /// The document camera needs real camera hardware, so it's unavailable in the simulator.
    static var isCameraAvailable: Bool { VNDocumentCameraViewController.isSupported }

    private var continuation: CheckedContinuation<[ReceiptImage]?, Never>?

    func pickImages(from source: Source, presentingFrom presenter: UIViewController) async -> [ReceiptImage]? {
        // A second request while one is open would orphan the first continuation.
        guard continuation == nil else { return nil }

        let picker: UIViewController = switch source {
        case .camera: makeDocumentCamera()
        case .photoLibrary: makePhotoPicker()
        }
        picker.presentationController?.delegate = self

        return await withCheckedContinuation { continuation in
            self.continuation = continuation
            presenter.present(picker, animated: true)
        }
    }

    private func makeDocumentCamera() -> UIViewController {
        let camera = VNDocumentCameraViewController()
        camera.delegate = self
        return camera
    }

    private func makePhotoPicker() -> UIViewController {
        var configuration = PHPickerConfiguration()
        configuration.filter = .images
        // A long receipt may have been photographed in parts; keep the order they're picked in.
        configuration.selectionLimit = 4
        configuration.selection = .ordered
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = self
        return picker
    }

    /// Resumes the waiting caller exactly once, after the picker has gone.
    private func finish(_ picker: UIViewController, with images: [ReceiptImage]?) {
        let continuation = self.continuation
        self.continuation = nil
        picker.dismiss(animated: true) {
            continuation?.resume(returning: images)
        }
    }

    private static func loadImage(from provider: NSItemProvider) async -> UIImage? {
        guard provider.canLoadObject(ofClass: UIImage.self) else { return nil }
        return await withCheckedContinuation { continuation in
            provider.loadObject(ofClass: UIImage.self) { object, _ in
                continuation.resume(returning: object as? UIImage)
            }
        }
    }
}

// MARK: - Delegates
//
// VisionKit's delegate protocol isn't marked as main-actor, even though it's always called
// on the main thread. `@preconcurrency` lets this main-actor class conform, and Swift
// checks at run time that the calls really do arrive on the main actor. The PhotosUI and
// UIKit protocols below are already main-actor, so they need nothing extra.

extension ReceiptImagePicker: @preconcurrency VNDocumentCameraViewControllerDelegate {
    func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
        let images = (0..<scan.pageCount).compactMap { ReceiptImage(scan.imageOfPage(at: $0)) }
        finish(controller, with: images)
    }

    func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
        finish(controller, with: nil)
    }

    func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: any Error) {
        finish(controller, with: nil)
    }
}

extension ReceiptImagePicker: PHPickerViewControllerDelegate {
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        guard !results.isEmpty else {
            finish(picker, with: nil)   // Cancel
            return
        }
        let providers = results.map(\.itemProvider)
        Task {
            var images: [ReceiptImage] = []
            for provider in providers {
                if let image = await Self.loadImage(from: provider), let receiptImage = ReceiptImage(image) {
                    images.append(receiptImage)
                }
            }
            // Picked, but nothing could be loaded: hand back an empty list so the scan
            // screen explains, instead of silently doing nothing.
            finish(picker, with: images)
        }
    }
}

extension ReceiptImagePicker: UIAdaptivePresentationControllerDelegate {
    /// Swiping the photo picker down counts as Cancel.
    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        let continuation = self.continuation
        self.continuation = nil
        continuation?.resume(returning: nil)
    }
}
