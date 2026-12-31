// swift-tools-version: 6.4

import PackageDescription

let package = Package(
  name: "minimal",
  platforms: [
    .macOS(.v15)
  ],
  dependencies: [
    .package(url: "https://github.com/SwiftTUI/swift-tui.git", exact: "1.0.0-alpha.10")
  ],
  targets: [
    .executableTarget(
      name: "minimal",
      dependencies: [.product(name: "SwiftTUICLI", package: "swift-tui")]
    )
  ],
  swiftLanguageModes: [.v6]
)
