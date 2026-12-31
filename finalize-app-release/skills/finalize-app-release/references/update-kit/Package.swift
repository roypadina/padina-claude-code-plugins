// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "UpdateKit",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.9.0"),
        .package(url: "https://github.com/roypadina/PadinaDesignSystem", "0.1.6"..<"0.3.0")
    ],
    targets: [
        .target(name: "UpdateKit", dependencies: ["PadinaDesignSystem", "Sparkle"]),
        .testTarget(name: "UpdateKitTests", dependencies: ["UpdateKit"])
    ]
)
