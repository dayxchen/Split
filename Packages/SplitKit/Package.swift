// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SplitKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "SplitKit", targets: ["SplitKit"]),
    ],
    targets: [
        .target(name: "SplitKit"),
        .testTarget(
            name: "SplitKitTests",
            dependencies: ["SplitKit"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
