// swift-tools-version: 6.4

import PackageDescription

let package = Package(
  name: "composer",
  platforms: [.macOS(.v15)],
  products: [
    .executable(name: "composer", targets: ["ComposerExample"])
  ],
  dependencies: [
    .package(url: "https://github.com/SwiftTUI/swift-tui.git", branch: "1.0.0-dev")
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
        .product(name: "SwiftTUITestSupport", package: "swift-tui"),
      ]
    ),
  ],
  swiftLanguageModes: [.v6]
)
