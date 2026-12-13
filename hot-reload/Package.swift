// swift-tools-version: 6.4
import PackageDescription

let package = Package(
  name: "hot-reload",
  platforms: [.macOS(.v15)],
  dependencies: [
    .package(url: "https://github.com/SwiftTUI/swift-tui.git", branch: "1.0.0-dev")
  ],
  targets: [
    .executableTarget(
      name: "HotReloadDemo",
      dependencies: [
        .product(name: "SwiftTUI", package: "swift-tui")
      ])
  ],
  swiftLanguageModes: [.v6]
)
