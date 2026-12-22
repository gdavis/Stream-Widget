// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "StreamServer",
    platforms: [.macOS(.v27)],
    products: [.library(name: "StreamServer", targets: ["StreamServer", "StreamEvents", "StreamHistory", "StreamProjects", "StreamTwitch"])],
    dependencies: [
        .package(url: "https://github.com/gdavis/LocalMCP", branch: "main"),
        .package(url: "https://github.com/modelcontextprotocol/swift-sdk.git", exact: "1.0.0")
    ],
    targets: [
        .target(name: "StreamEvents"),
        .target(name: "StreamHistory", dependencies: ["StreamEvents"], resources: [.process("History.xcdatamodeld")]),
        .target(name: "StreamProjects", dependencies: ["StreamEvents"]),
        .target(name: "StreamTwitch", dependencies: ["StreamEvents"]),
        .target(name: "StreamServer", dependencies: [
            "StreamEvents",
            "LocalMCP",
            .product(name: "MCP", package: "swift-sdk")
        ])
    ]
)
