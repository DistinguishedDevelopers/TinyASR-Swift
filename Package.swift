// swift-tools-version: 6.0
import PackageDescription
import Foundation

// Set TINYASR_LOCAL_BINARY=1 after running scripts/build-xcframework.sh to develop against a local build
// (Binaries/CTinyASR.xcframework) instead of the published release asset.
let useLocalBinary = ProcessInfo.processInfo.environment["TINYASR_LOCAL_BINARY"] == "1"

let package = Package(
    name: "TinyASR",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "TinyASR", targets: ["TinyASR"]),
    ],
    targets: [
        // Prebuilt universal (arm64 + x86_64) static library + C header of https://github.com/dkaraush/tinyasr.
        useLocalBinary
            ? .binaryTarget(name: "CTinyASR", path: "Binaries/CTinyASR.xcframework")
            : .binaryTarget(
                name: "CTinyASR",
                url: "https://github.com/DistinguishedDevelopers/TinyASR-Swift/releases/download/1.0.0/CTinyASR.xcframework.zip",
                checksum: "6d71f8f4a1efa3402d989929d6b00a5259c774cac3b6300a1f1b3d4d2cc2f4a0"
            ),
        .target(name: "TinyASR", dependencies: ["CTinyASR"]),
        .testTarget(name: "TinyASRTests", dependencies: ["TinyASR"]),
    ]
)
