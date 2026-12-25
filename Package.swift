// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LimpiaMyMac",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "LimpiaMyMac", targets: ["LimpiaMyMac"])
    ],
    targets: [
        .target(
            name: "LimpiaMyMacCore",
            path: "Sources/LimpiaMyMacCore"
        ),
        .executableTarget(
            name: "LimpiaMyMac",
            dependencies: ["LimpiaMyMacCore"],
            path: "Sources/LimpiaMyMac"
        ),
        .testTarget(
            name: "LimpiaMyMacTests",
            dependencies: ["LimpiaMyMacCore"],
            path: "Tests/LimpiaMyMacTests"
        )
    ]
)
