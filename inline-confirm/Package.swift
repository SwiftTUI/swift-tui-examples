// swift-tools-version: 6.4

import PackageDescription

let package = Package(
  name: "inline-confirm",
  platforms: [.macOS(.v15)],
  products: [.executable(name: "inline-confirm", targets: ["InlineConfirm"])],
  dependencies: [
    .package(url: "https://github.com/SwiftTUI/swift-tui.git", exact: "1.0.0-alpha.12")
  ],
  targets: [
    .executableTarget(
      name: "InlineConfirm",
      dependencies: [.product(name: "SwiftTUICLI", package: "swift-tui")])
  ]
)
