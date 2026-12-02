// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "RecordmeCore",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "RecordmeCore", targets: ["RecordmeCore"]),
        .library(name: "RecordmeMCP", targets: ["RecordmeMCP"]),
        .executable(name: "recordme-wer", targets: ["recordme-wer"]),
        .executable(name: "recordme-mcp", targets: ["recordme-mcp"]),
    ],
    targets: [
        .target(name: "RecordmeCore"),
        .target(name: "RecordmeMCP", dependencies: ["RecordmeCore"]),
        .executableTarget(name: "recordme-wer", dependencies: ["RecordmeCore"]),
        .executableTarget(name: "recordme-mcp", dependencies: ["RecordmeCore", "RecordmeMCP"]),
        .testTarget(name: "RecordmeCoreTests", dependencies: ["RecordmeCore", "RecordmeMCP"]),
    ]
)
