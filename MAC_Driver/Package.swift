// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "DexDock",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "DexDock", targets: ["DexDock"])
    ],
    targets: [
        .target(
            name: "CUDPBroadcaster",
            path: "Sources/CUDPBroadcaster",
            publicHeadersPath: "include"
        ),
        .executableTarget(
            name: "DexDock",
            dependencies: ["CUDPBroadcaster"],
            path: "Sources/DexDock"
        )
    ],
    cxxLanguageStandard: .cxx17
)
