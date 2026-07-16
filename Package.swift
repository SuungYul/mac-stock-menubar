// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "HynixTicker",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "HynixTicker", targets: ["HynixTicker"])
    ],
    targets: [
        .executableTarget(name: "HynixTicker"),
        .testTarget(
            name: "HynixTickerTests",
            dependencies: ["HynixTicker"]
        )
    ]
)
