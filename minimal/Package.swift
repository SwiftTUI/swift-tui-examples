// swift-tools-version: 6.4

import PackageDescription

let package = Package(
  name: "minimal",
  platforms: [
    .macOS(.v15)
  ],
  dependencies: [
    .package(url: "https://github.com/SwiftTUI/swift-tui.git", branch: "1.0.0-dev")
  ],
  targets: [
    .executableTarget(
      name: "minimal",
      dependencies: [.product(name: "SwiftTUICLI", package: "swift-tui")]
    )
  ],
  swiftLanguageModes: [.v6]
)
