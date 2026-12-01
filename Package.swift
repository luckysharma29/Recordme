// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "RecordmeCore",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "RecordmeCore", targets: ["RecordmeCore"]),
        .executable(name: "recordme-wer", targets: ["recordme-wer"]),
    ],
    targets: [
        .target(name: "RecordmeCore"),
        .executableTarget(name: "recordme-wer", dependencies: ["RecordmeCore"]),
        .testTarget(name: "RecordmeCoreTests", dependencies: ["RecordmeCore"]),
    ]
)
