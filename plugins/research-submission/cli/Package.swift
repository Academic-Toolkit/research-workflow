// swift-tools-version: 6.0
// research-submission: the tools of the research-submission plugin (#42).

import PackageDescription

let package = Package(
    name: "ResearchSubmission",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "research-submission", targets: ["ResearchSubmissionCLI"]),
        .library(name: "ResearchSubmissionKit", targets: ["ResearchSubmissionKit"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.5.0"),
        .package(url: "https://github.com/jpsim/Yams.git", from: "5.1.0"),
        // SHA-256 outside macOS, where CryptoKit does not exist. 4.3 is the last minor version that builds with
        // Swift 6.0.
        .package(url: "https://github.com/apple/swift-crypto.git", .upToNextMinor(from: "4.3.1")),
    ],
    targets: [
        .target(
            name: "ResearchSubmissionKit",
            dependencies: [
                .product(name: "Yams", package: "Yams"),
                .product(name: "Crypto", package: "swift-crypto", condition: .when(platforms: [.linux, .windows])),
            ]
        ),
        .executableTarget(
            name: "ResearchSubmissionCLI",
            dependencies: [
                "ResearchSubmissionKit",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ]
        ),
        .testTarget(
            name: "ResearchSubmissionKitTests",
            dependencies: [
                "ResearchSubmissionKit",
                .product(name: "Crypto", package: "swift-crypto", condition: .when(platforms: [.linux, .windows])),
            ],
            resources: [.copy("Fixtures")]
        ),
    ]
)
