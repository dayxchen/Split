import SplitKit
import UIKit

/// Runs the scan part of a new split: checks the camera, picks images, reads them, and
/// hands back a parsed receipt. A small coordinator of its own, so `AppCoordinator`
/// doesn't fill up with permission alerts and picker plumbing.
@MainActor
final class ScanFlow {
    /// Called with the parsed receipt, while the "Reading receipt" screen is on top.
    var onReceipt: ((ParsedReceipt) -> Void)?
    /// Called when the user gives up on scanning and types the items instead.
    var onEnterManually: (() -> Void)?

    private let navigationController: UINavigationController
    private let recognizer: any TextRecognizing
    private let parser: ReceiptParser
    private let cameraAuthorization: any CameraAuthorizing
    private let picker = ReceiptImagePicker()

    init(
        navigationController: UINavigationController,
        recognizer: any TextRecognizing,
        parser: ReceiptParser,
        cameraAuthorization: any CameraAuthorizing
    ) {
        self.navigationController = navigationController
        self.recognizer = recognizer
        self.parser = parser
        self.cameraAuthorization = cameraAuthorization
    }

    func start(from source: ReceiptImagePicker.Source) {
        Task { await pickAndRead(from: source, into: nil) }
    }

    // MARK: - Flow

    /// - Parameter viewModel: The scan screen already showing, when this is a retry.
    private func pickAndRead(from source: ReceiptImagePicker.Source, into viewModel: ScanViewModel?) async {
        if source == .camera {
            guard await ensureCameraAccess() else { return }
        }
        guard let images = await picker.pickImages(from: source, presentingFrom: navigationController) else {
            return   // Cancelled: stay where we were.
        }

        let scan = viewModel ?? showScanScreen(retrying: source)
        scan.read(images)
    }

    private func showScanScreen(retrying source: ReceiptImagePicker.Source) -> ScanViewModel {
        let viewModel = ScanViewModel(recognizer: recognizer, parser: parser)
        viewModel.onReceipt = { [weak self] in self?.onReceipt?($0) }
        viewModel.onEnterManually = { [weak self] in self?.onEnterManually?() }
        viewModel.onRetry = { [weak self, weak viewModel] in
            guard let self, let viewModel else { return }
            Task { await self.pickAndRead(from: source, into: viewModel) }
        }
        navigationController.pushViewController(ScanViewController(viewModel: viewModel), animated: true)
        return viewModel
    }

    // MARK: - Camera access

    /// Whether the document camera can be shown. When it can't, explains why and offers
    /// the photo library instead, so the user is never stuck.
    private func ensureCameraAccess() async -> Bool {
        guard ReceiptImagePicker.isCameraAvailable else {
            showCameraAlert(
                title: String(localized: "No camera available"),
                message: String(localized: "Scanning needs a camera. You can choose a photo of the receipt instead."),
                offersSettings: false
            )
            return false
        }

        switch cameraAuthorization.access {
        case .authorized:
            return true
        case .notDetermined:
            if await cameraAuthorization.requestAccess() { return true }
        case .denied:
            break
        }
        showCameraAlert(
            title: String(localized: "Camera access is off"),
            message: String(localized: "To scan receipts, allow camera access for Split in Settings. Or choose a photo of the receipt instead."),
            offersSettings: true
        )
        return false
    }

    private func showCameraAlert(title: String, message: String, offersSettings: Bool) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: String(localized: "Choose Photo"), style: .default) { [weak self] _ in
            self?.start(from: .photoLibrary)
        })
        if offersSettings, let url = URL(string: UIApplication.openSettingsURLString) {
            alert.addAction(UIAlertAction(title: String(localized: "Open Settings"), style: .default) { _ in
                UIApplication.shared.open(url)
            })
        }
        alert.addAction(UIAlertAction(title: String(localized: "Cancel"), style: .cancel))
        navigationController.present(alert, animated: true)
    }
}
