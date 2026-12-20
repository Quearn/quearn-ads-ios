// swift-tools-version:5.5
import PackageDescription

let package = Package(
    name: "QuearnAds",
    platforms: [.iOS(.v13), .macOS(.v10_15)],
    products: [
        .library(name: "QuearnAds", targets: ["QuearnAds"]),
        .library(name: "QuearnAdsCore", targets: ["QuearnAdsCore"]),
    ],
    targets: [
        // Foundation only: wire format, requests, loader rules, events, consent. Builds on macOS too.
        .target(name: "QuearnAdsCore"),
        // UIKit and SwiftUI views. Everything inside is wrapped in #if canImport(UIKit).
        .target(
            name: "QuearnAds",
            dependencies: ["QuearnAdsCore"],
            resources: [.copy("PrivacyInfo.xcprivacy")]
        ),
        .testTarget(name: "QuearnAdsCoreTests", dependencies: ["QuearnAdsCore"]),
    ]
)
