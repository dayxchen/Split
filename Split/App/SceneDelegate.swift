import UIKit

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private var coordinator: AppCoordinator?

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }

        let window = UIWindow(windowScene: windowScene)
        let coordinator = AppCoordinator(window: window, dependencies: Self.makeDependencies())
        coordinator.start()

        self.window = window
        self.coordinator = coordinator
    }

    private static func makeDependencies() -> AppDependencies {
        #if DEBUG
        // Demo launches use a throwaway store, so sample data never mixes with real splits.
        if DemoLaunch.requestedScreen != nil {
            return AppDependencies(repository: CoreDataSplitRepository(stack: CoreDataStack(inMemory: true)))
        }
        #endif
        return AppDependencies()
    }
}
