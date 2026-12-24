// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TrackTagger",
    platforms: [.macOS(.v15)],
    dependencies: [.package(url: "https://github.com/sbooth/CXXTagLib", exact: "2.3.2")],
    targets: [
        .target(name: "TagCore", dependencies: [.product(name: "taglib", package: "CXXTagLib")]),
        .executableTarget(name: "TrackTagger", dependencies: ["TagCore"], swiftSettings: [.enableUpcomingFeature("BareSlashRegexLiterals")]),
        .testTarget(name: "TrackTaggerTests", dependencies: ["TrackTagger"]),
    ],
    swiftLanguageModes: [.v5],
    cxxLanguageStandard: .cxx17
)
