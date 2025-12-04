// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "SorobanSwiftSDK",
    platforms: [
        .iOS(.v16),
        .macOS(.v14)
    ],
    products: [
        // The library your iOS app can import
        .library(
            name: "SorobanSwiftSDK",
            targets: ["SorobanSwiftSDK"]
        ),
    ],
    dependencies: [
        // Add external packages here if needed in the future
        // Example:
        // .package(url: "https://github.com/apple/swift-crypto.git", from: "2.0.0")
    ],
    targets: [
        // Main SDK target
        .target(
            name: "SorobanSwiftSDK",
            dependencies: []
        ),

        // Test target with WASM resource included
        .testTarget(
            name: "SorobanSwiftSDKTests",
            dependencies: ["SorobanSwiftSDK"],
            resources: [
                .process("lifetime_pass.wasm")
            ]
        ),
    ]
)


