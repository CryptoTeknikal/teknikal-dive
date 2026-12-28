// swift-tools-version:5.9
import PackageDescription

#if os(Windows)
    let webview = Context.packageDirectory + "/.webview2/package/build/native"
    let targets: [Target] = [
        .target(
            name: "CWindows",
            cxxSettings: [
                .define("_ALLOW_COMPILER_AND_STL_VERSION_MISMATCH"), .define("NOMINMAX"),
                .define("UNICODE"),
                .unsafeFlags(["-I\(webview)/include"]),
            ],
            linkerSettings: [.unsafeFlags(["-L\(webview)/x64"]), .linkedLibrary("WebView2LoaderStatic")]),
        .target(name: "DiveCore", dependencies: ["CWindows"], exclude: ["SocketServer.swift"]),
        .target(name: "DiveWindows", dependencies: ["DiveCore", "CWindows"]),
        .executableTarget(
            name: "TeknikalDive", dependencies: ["DiveWindows"], path: "Sources/TeknikalDiveWindows",
            linkerSettings: [.unsafeFlags(["-Xlinker", "/SUBSYSTEM:WINDOWS", "-Xlinker", "/ENTRY:mainCRTStartup"])]),
        .testTarget(name: "DiveCoreTests", dependencies: ["DiveCore", "CWindows"]),
        .testTarget(name: "DiveWindowsTests", dependencies: ["DiveWindows"]),
    ]
#else
    var targets: [Target] = [
        .target(name: "DiveCore", exclude: ["WindowsLink.swift", "WindowsSocketServer.swift"]),
        .testTarget(name: "DiveCoreTests", dependencies: ["DiveCore"]),
    ]
#endif
#if os(macOS)
    targets += [
        .executableTarget(name: "TeknikalDive", dependencies: ["DiveCore"]),
        .testTarget(name: "TeknikalDiveTests", dependencies: ["TeknikalDive", "DiveCore"]),
    ]
#endif

let package = Package(
    name: "TeknikalDive", platforms: [.macOS(.v14)], targets: targets, cxxLanguageStandard: .cxx17)
