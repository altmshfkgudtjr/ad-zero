// swift-tools-version: 5.9
import PackageDescription
import Foundation

let package = Package(
    name: "AdZero",
    platforms: [.macOS(.v13)],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.10.1")
    ],
    targets: [
        .target(name: "AdCore", path: ".", exclude: [
            "app", "tests", "scripts", "docs", "Resources", "README.md", "LICENSE", "THIRD_PARTY_NOTICES.md"
        ] + (FileManager.default.fileExists(atPath: "Ad-Zero.dmg") ? ["Ad-Zero.dmg"] : []),
            sources: ["core", "kakao-talk"]),
        .executableTarget(name: "AdZero", dependencies: [
            "AdCore", .product(name: "Sparkle", package: "Sparkle")
        ], path: "app"),
        .testTarget(name: "AdCoreTests", dependencies: ["AdCore"], path: "tests")
    ]
)
