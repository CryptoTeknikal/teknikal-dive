// swift-tools-version:5.9
import PackageDescription

var targets: [Target] = [
    .target(name: "DiveCore"),
    .testTarget(name: "DiveCoreTests", dependencies: ["DiveCore"]),
]
#if os(macOS)
    targets.append(.executableTarget(name: "TeknikalDive", dependencies: ["DiveCore"]))
#endif

let package = Package(name: "TeknikalDive", platforms: [.macOS(.v14)], targets: targets)
