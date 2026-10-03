// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "LiteracyKit",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "LiteracyKit", targets: ["LiteracyKit"]),
        // Just the dictionary file. Linked by the keyboard extension only, so it ships once.
        .library(name: "LiteracyDictionary", targets: ["LiteracyDictionary"]),
    ],
    targets: [
        .target(name: "LiteracyKit"),
        .target(
            name: "LiteracyDictionary",
            resources: [.copy("Resources/cedict.sqlite")]
        ),
        .testTarget(
            name: "LiteracyKitTests",
            dependencies: ["LiteracyKit", "LiteracyDictionary"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
