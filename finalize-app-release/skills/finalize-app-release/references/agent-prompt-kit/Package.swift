// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "AgentPromptKit", platforms: [.macOS(.v14)], targets: [.target(name: "AgentPromptKit"), .testTarget(name: "AgentPromptKitTests", dependencies: ["AgentPromptKit"])])
