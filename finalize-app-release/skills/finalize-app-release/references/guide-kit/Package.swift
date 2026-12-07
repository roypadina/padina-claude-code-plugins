// swift-tools-version: 5.9
// Only so the kit builds and tests by itself: `swift test` (Swift 5 mode) and
// `swift test -Xswiftc -swift-version -Xswiftc 6` (Swift 6 mode). Apps vendor the files; they never depend on this.
import PackageDescription

let package = Package(
    name: "GuideKit",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "GuideKit"),
        .testTarget(name: "GuideKitTests", dependencies: ["GuideKit"])
    ]
)
