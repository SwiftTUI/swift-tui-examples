// swift-tools-version: 6.4

import PackageDescription

let package = Package(
  name: "argparse-demo",
  platforms: [.macOS(.v15)],
  products: [
    .executable(name: "argparse-demo", targets: ["ArgParseDemo"])
  ],
  dependencies: [
    .package(url: "https://github.com/SwiftTUI/swift-tui.git", exact: "1.0.0-alpha.12")
  ],
  targets: [
    .executableTarget(
      name: "ArgParseDemo",
      dependencies: [
        .product(name: "SwiftTUI", package: "swift-tui")
      ]
    )
  ]
)
