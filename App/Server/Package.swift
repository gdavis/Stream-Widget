// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "StreamServer",
    platforms: [.macOS(.v27)],
    products: [.library(name: "StreamServer", targets: ["StreamServer", "StreamAgents", "StreamEvents", "StreamHistory", "StreamProjects", "StreamSpeech", "StreamTwitch"])],
    dependencies: [
        .package(url: "https://github.com/dduan/TOMLDecoder.git", from: "0.4.5"),
        .package(url: "https://github.com/gdavis/LocalMCP", from: "0.2.0"),
        .package(url: "https://github.com/modelcontextprotocol/swift-sdk.git", exact: "1.0.0")
    ],
    targets: [
        .target(name: "StreamAgents", dependencies: ["TOMLDecoder"]),
        .target(name: "StreamEvents"),
        .target(name: "StreamHistory", dependencies: ["StreamEvents"], resources: [.process("History.xcdatamodeld")]),
        .target(name: "StreamProjects", dependencies: ["StreamEvents"]),
        .target(name: "StreamSpeech", dependencies: ["StreamEvents", .product(name: "MCP", package: "swift-sdk")]),
        .target(name: "StreamTwitch", dependencies: ["StreamEvents"]),
        .target(name: "StreamServer", dependencies: [
            "StreamEvents",
            "LocalMCP",
            .product(name: "MCP", package: "swift-sdk")
        ])
    ]
)
