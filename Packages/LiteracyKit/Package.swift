// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "LiteracyKit",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "LiteracyKit", targets: ["LiteracyKit"]),
        // Just the dictionary file. Linked by the keyboard extension only, so it ships once.
        .library(name: "LiteracyDictionary", targets: ["LiteracyDictionary"]),
        // The pinyin engine (librime). Linked by the keyboard extension only.
        .library(name: "RimeEngine", targets: ["RimeEngine"]),
        // Build-time tool: compiles the pinyin schema and dictionary (tools/build_rime_dict.py).
        .executable(name: "rime-compile", targets: ["RimeCompile"]),
    ],
    dependencies: [
        .package(url: "https://github.com/ghostflyby/librime-xcframework.git", exact: "1.17.0-pack.9.1.0"),
    ],
    targets: [
        .target(name: "LiteracyKit"),
        .target(
            name: "RimeEngine",
            dependencies: [
                .product(name: "Rime", package: "librime-xcframework"),
                .product(name: "RimeStatic", package: "librime-xcframework"),
            ],
            resources: [.copy("Resources/rime")],
            linkerSettings: [.linkedLibrary("c++")]
        ),
        .executableTarget(name: "RimeCompile", dependencies: ["RimeEngine"]),
        .testTarget(name: "RimeEngineTests", dependencies: ["RimeEngine"], resources: [.copy("Fixtures")]),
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
