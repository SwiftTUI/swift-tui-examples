// swift-tools-version: 6.4

import PackageDescription

let package = Package(
  name: "composer",
  platforms: [.macOS(.v15)],
  products: [
    .executable(name: "composer", targets: ["ComposerExample"])
  ],
  dependencies: [
    .package(url: "https://github.com/SwiftTUI/swift-tui.git", exact: "1.0.0-alpha.11"),
    .package(url: "https://github.com/SwiftTUI/swift-tui-core.git", exact: "1.0.0-alpha.12"),
  ],
  targets: [
    .executableTarget(
      name: "ComposerExample",
      dependencies: [.product(name: "SwiftTUI", package: "swift-tui")]
    ),
    .testTarget(
      name: "ComposerExampleTests",
      dependencies: [
        "ComposerExample",
        .product(name: "SwiftTUITestSupport", package: "swift-tui-core"),
      ]
    ),
  ],
  swiftLanguageModes: [.v6]
)
