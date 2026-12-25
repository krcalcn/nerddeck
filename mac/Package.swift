// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "NerdDeck",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "NerdDeckCore", targets: ["NerdDeckCore"]),
        .library(name: "NerdDeckSystem", targets: ["NerdDeckSystem"]),
    ],
    targets: [
        .target(name: "NerdDeckCore"),
        .target(name: "NerdDeckSystem", dependencies: ["NerdDeckCore"]),
        .executableTarget(name: "NerdDeck", dependencies: ["NerdDeckCore", "NerdDeckSystem"]),
        .testTarget(name: "NerdDeckCoreTests", dependencies: ["NerdDeckCore"]),
        .testTarget(name: "NerdDeckSystemTests", dependencies: ["NerdDeckSystem"]),
    ]
)
