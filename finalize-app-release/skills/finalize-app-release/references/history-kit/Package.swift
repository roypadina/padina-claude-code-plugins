// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "HistoryKit",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/roypadina/PadinaDesignSystem", "0.1.6"..<"0.3.0")
    ],
    targets: [
        .target(name: "HistoryKit", dependencies: [
            .product(name: "PadinaDesignSystem", package: "PadinaDesignSystem", condition: .when(platforms: [.macOS]))
        ]),
        .executableTarget(name: "HistoryKitWriter", dependencies: ["HistoryKit"]),
        .testTarget(name: "HistoryKitTests", dependencies: ["HistoryKit", "HistoryKitWriter"], resources: [.copy("vectors.json")])
    ]
)
