// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "LiteracyKit",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "LiteracyKit", targets: ["LiteracyKit"]),
        // Just the dictionary file. Linked by the keyboard extension only, so it ships once.
        .library(name: "LiteracyDictionary", targets: ["LiteracyDictionary"]),
        // The keyboard's logic: the common parts, the two modes and the controller between them.
        .library(name: "KeyboardKit", targets: ["KeyboardKit"]),
        .library(name: "KeyboardCommon", targets: ["KeyboardCommon"]),
        // The pinyin engine (librime). Linked by the keyboard extension only.
        .library(name: "RimeEngine", targets: ["RimeEngine"]),
        // Build-time tool: compiles the pinyin schema and dictionary (tools/build_rime_dict.py).
        .executable(name: "rime-compile", targets: ["RimeCompile"]),
        // Build-time tool: the pass line for good example sentences (tools/build_dict.py).
        .executable(name: "sentence-line", targets: ["SentenceLine"]),
    ],
    dependencies: [
        .package(url: "https://github.com/ghostflyby/librime-xcframework.git", exact: "1.17.0-pack.9.1.0"),
    ],
    targets: [
        .target(name: "LiteracyKit", resources: [.copy("Resources/licences.txt")]),
        // Keys, bar items, input, collection: what both keyboard modes share.
        .target(name: "KeyboardCommon", dependencies: ["LiteracyKit"]),
        // The two modes depend on the common parts and never on each other.
        .target(name: "KeyboardSearch", dependencies: ["KeyboardCommon", "LiteracyKit"]),
        .target(name: "KeyboardTyping", dependencies: ["KeyboardCommon", "LiteracyKit"]),
        .target(name: "KeyboardKit", dependencies: ["KeyboardCommon", "KeyboardSearch", "KeyboardTyping", "RimeEngine"]),
        .testTarget(name: "KeyboardCommonTests", dependencies: ["KeyboardCommon", "LiteracyKit"]),
        .testTarget(name: "KeyboardSearchTests",
                    dependencies: ["KeyboardSearch", "KeyboardCommon", "LiteracyKit", "LiteracyDictionary"]),
        .testTarget(name: "KeyboardTypingTests", dependencies: ["KeyboardTyping", "KeyboardCommon", "LiteracyKit"]),
        .testTarget(name: "KeyboardKitTests",
                    dependencies: ["KeyboardKit", "KeyboardSearch", "KeyboardTyping", "KeyboardCommon", "LiteracyKit",
                                   "RimeEngine", "LiteracyDictionary"]),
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
        .executableTarget(name: "SentenceLine", dependencies: ["LiteracyKit"]),
        .testTarget(name: "RimeEngineTests", dependencies: ["RimeEngine", "LiteracyKit"], resources: [.copy("Fixtures")]),
        .target(
            name: "LiteracyDictionary",
            resources: [.copy("Resources/cedict.sqlite"), .copy("Resources/sentences.sqlite")]
        ),
        .testTarget(
            name: "LiteracyKitTests",
            dependencies: ["LiteracyKit", "LiteracyDictionary", "KeyboardCommon"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
