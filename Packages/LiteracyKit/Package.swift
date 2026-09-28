// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "LiteracyKit",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "LiteracyKit", targets: ["LiteracyKit"]),
    ],
    targets: [
        .target(
            name: "LiteracyKit",
            resources: [.copy("Resources/cedict.sqlite")]
        ),
        .testTarget(
            name: "LiteracyKitTests",
            dependencies: ["LiteracyKit"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
