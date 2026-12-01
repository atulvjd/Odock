// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Odock",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "Odock", targets: ["Odock"])],
    targets: [.executableTarget(name: "Odock", swiftSettings: [.swiftLanguageMode(.v5)])]
)
