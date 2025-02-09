// swift-tools-version: 5.9
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "TuyaKit",
    platforms: [
        .macOS(.v14),
        .iOS(.v13),
        .visionOS(.v1)
    ],
    products: [
        // Products define the executables and libraries a package produces, making them visible to other packages.
        .library(
            name: "TuyaKit",
            targets: ["TuyaKit"]),
    ],
    dependencies: [
        // HTTP client library built on SwiftNIO
        .package(url: "https://github.com/Flight-School/AnyCodable", from: "0.6.7"),
        .package(url: "https://github.com/apple/swift-log", from: "1.6.2"),
        .package(url: "https://github.com/dagronf/BytesParser", from: "1.0.0"),
        .package(url: "https://github.com/dclelland/Lerp", from: "2.2.1"),
    ],
    targets: [
        // Targets are the basic building blocks of a package, defining a module or a test suite.
        // Targets can depend on other targets in this package and products from dependencies.
        .target(
            name: "TuyaKit",
            dependencies: [
                .product(name: "AnyCodable", package: "AnyCodable"),
                .product(name: "BytesParser", package: "BytesParser"),
                .product(name: "Logging", package: "swift-log"),
                .product(name: "Lerp", package: "Lerp"),
            ]
        ),
        .testTarget(
            name: "TuyaKitTests",
            dependencies: ["TuyaKit"]
        ),
    ]
)
