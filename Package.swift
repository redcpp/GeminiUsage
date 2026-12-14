// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "GeminiUsage",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "GeminiUsage", targets: ["GeminiUsage"])
    ],
    targets: [
        .executableTarget(
            name: "GeminiUsage",
            path: "Sources/GeminiUsage"
        )
    ]
)
