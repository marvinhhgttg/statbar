// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "StatBarWidgetCore", platforms: [.macOS(.v14)],
    products: [.library(name: "StatBarWidgetCore", targets: ["StatBarWidgetCore"])],
    targets: [.target(name: "StatBarWidgetCore", path: "Sources"),
              .testTarget(name: "StatBarWidgetCoreTests", dependencies: ["StatBarWidgetCore"], path: "Tests")],
    swiftLanguageModes: [.v6])
