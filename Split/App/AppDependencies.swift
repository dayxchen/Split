import Foundation
import SplitKit

/// The composition root: the one place where the app's long-lived services are created.
///
/// Screens receive only what they need through their initializers, never by reaching for
/// singletons, so every view model can be built in a test with fakes.
@MainActor
final class AppDependencies {
    let moneyFormatter: MoneyFormatter
    let calculator: SplitCalculator
    let parser: ReceiptParser
    let textRecognizer: any TextRecognizing
    let cameraAuthorization: any CameraAuthorizing
    let repository: any SplitRepository

    init(
        moneyFormatter: MoneyFormatter = MoneyFormatter(),
        calculator: SplitCalculator = SplitCalculator(),
        parser: ReceiptParser = ReceiptParser(),
        textRecognizer: any TextRecognizing = VisionTextRecognizer(),
        cameraAuthorization: any CameraAuthorizing = SystemCameraAuthorization(),
        repository: (any SplitRepository)? = nil
    ) {
        self.moneyFormatter = moneyFormatter
        self.calculator = calculator
        self.parser = parser
        self.textRecognizer = textRecognizer
        self.cameraAuthorization = cameraAuthorization
        self.repository = repository ?? CoreDataSplitRepository(stack: CoreDataStack())
    }
}
