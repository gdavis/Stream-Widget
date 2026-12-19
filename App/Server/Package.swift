// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "StreamServer",
    platforms: [.macOS(.v27)],
    products: [.library(name: "StreamServer", targets: ["StreamServer", "StreamEvents", "StreamHistory", "StreamProjects", "StreamTwitch"])],
    dependencies: [
        .package(url: "https://github.com/vapor/vapor.git", exact: "5.0.0-beta.7", traits: []),
        .package(url: "https://github.com/modelcontextprotocol/swift-sdk.git", exact: "1.0.0"),
        .package(url: "https://github.com/apple/swift-http-types", from: "1.7.0"),
        .package(url: "https://github.com/apple/swift-configuration.git", from: "1.0.0")
    ],
    targets: [
        .target(name: "StreamEvents"),
        .target(name: "StreamHistory", dependencies: ["StreamEvents"], resources: [.process("History.xcdatamodeld")]),
        .target(name: "StreamProjects", dependencies: ["StreamEvents"]),
        .target(name: "StreamTwitch", dependencies: ["StreamEvents"]),
        .target(name: "StreamServer", dependencies: [
            "StreamEvents",
            .product(name: "Vapor", package: "vapor"),
            .product(name: "MCP", package: "swift-sdk"),
            .product(name: "HTTPTypes", package: "swift-http-types"),
            .product(name: "Configuration", package: "swift-configuration")
        ])
    ]
)
