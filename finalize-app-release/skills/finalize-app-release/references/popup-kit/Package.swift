// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "PopupKit",
    platforms: [.macOS(.v14)],
    products: [.library(name: "PopupKit", targets: ["PopupKit"])],
    dependencies: [.package(url: "https://github.com/roypadina/PadinaDesignSystem", exact: "0.1.9")],
    targets: [
        .target(name: "PopupKit"),
        .testTarget(name: "PopupKitTests", dependencies: ["PopupKit", "PadinaDesignSystem"])
    ]
)
