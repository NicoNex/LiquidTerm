// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "VibeTerm",
    platforms: [.macOS("26.0")],
    dependencies: [
        .package(url: "https://github.com/migueldeicaza/SwiftTerm", from: "1.99.5"),
    ],
    targets: [
        .executableTarget(
            name: "VibeTerm",
            dependencies: [.product(name: "SwiftTerm", package: "SwiftTerm")],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
