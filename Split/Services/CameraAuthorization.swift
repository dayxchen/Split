import AVFoundation

/// Whether Split may use the camera.
enum CameraAccess: Sendable {
    case authorized
    case notDetermined
    /// Turned off by the user, or blocked by Screen Time or a device profile.
    case denied
}

/// Camera permission, behind a protocol so the scan flow's decisions can be tested.
protocol CameraAuthorizing: Sendable {
    var access: CameraAccess { get }
    /// Shows the system prompt. Returns whether access was granted.
    func requestAccess() async -> Bool
}

struct SystemCameraAuthorization: CameraAuthorizing {
    var access: CameraAccess {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: .authorized
        case .notDetermined: .notDetermined
        case .denied, .restricted: .denied
        @unknown default: .denied
        }
    }

    func requestAccess() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .video)
    }
}
