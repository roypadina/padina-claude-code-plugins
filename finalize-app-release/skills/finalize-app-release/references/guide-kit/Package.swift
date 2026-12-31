// swift-tools-version: 5.9
// Only so the kit builds and tests by itself: `swift test` (Swift 5 mode) and
// `swift test -Xswiftc -swift-version -Xswiftc 6` (Swift 6 mode). Apps vendor the files; they never depend on this.
// The window draws in the shared look (PadinaDesignSystem), which every app using the kit already has.
import PackageDescription

let package = Package(
    name: "GuideKit",
    platforms: [.macOS(.v14)],
    dependencies: [.package(url: "https://github.com/roypadina/PadinaDesignSystem", "0.1.6"..<"0.3.0")],
    targets: [
        .target(name: "GuideKit", dependencies: ["PadinaDesignSystem"]),
        .testTarget(name: "GuideKitTests", dependencies: ["GuideKit"])
    ]
)
