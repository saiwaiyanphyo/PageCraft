// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Pagecraft",
    platforms: [.macOS("13.4")],
    targets: [
        .executableTarget(
            name: "Pagecraft",
            path: "Sources/Pagecraft"
        )
    ]
)
