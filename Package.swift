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
        .library(
            name: "TuyaKit",
            targets: ["TuyaKit"]
        ),
    ],
    dependencies: [
        .package(path: "../SmartHomeAdditions"),
        .package(url: "https://github.com/Flight-School/AnyCodable", from: "0.6.7"),
        .package(url: "https://github.com/apple/swift-log", from: "1.6.2"),
        .package(url: "https://github.com/dagronf/BytesParser", from: "1.0.0"),
        .package(url: "https://github.com/dclelland/Lerp", from: "2.2.1"),
        .package(url: "https://github.com/krzyzanowskim/CryptoSwift", from: "1.10.0"),
        .package(url: "https://github.com/SwiftyJSON/SwiftyJSON", from: "5.0.2"),
        .package(url: "https://github.com/apple/swift-nio", from: "2.81.0"),
        .package(url: "https://github.com/apple/swift-async-algorithms", from: "1.0.0"),
        .package(url: "https://github.com/JohnSundell/Codextended", from: "0.3.0"),
    ],
    targets: [
        .target(
            name: "TuyaKit",
            dependencies: [
                .product(name: "SmartHomeAdditions", package: "SmartHomeAdditions"),
                .product(name: "NIO", package: "swift-nio"),
                .product(name: "NIOFoundationCompat", package: "swift-nio"),
                .product(name: "AsyncAlgorithms", package: "swift-async-algorithms"),
                .product(name: "Logging", package: "swift-log"),
                
                .product(name: "AnyCodable", package: "AnyCodable"),
                .product(name: "BytesParser", package: "BytesParser"),
                .product(name: "Lerp", package: "Lerp"),
                .product(name: "CryptoSwift", package: "CryptoSwift"),
                .product(name: "SwiftyJSON", package: "SwiftyJSON"),
                .product(name: "Codextended", package: "Codextended"),
            ],
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        .testTarget(
            name: "TuyaKitTests",
            dependencies: ["TuyaKit"]
        ),
    ]
)
