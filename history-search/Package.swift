// swift-tools-version: 6.4

import PackageDescription

let package = Package(
  name: "history-search",
  platforms: [.macOS(.v15)],
  products: [
    .executable(name: "history-search", targets: ["HistorySearch"])
  ],
  dependencies: [
    .package(url: "https://github.com/SwiftTUI/swift-tui.git", exact: "1.0.0-alpha.12"),
    .package(url: "https://github.com/SwiftTUI/swift-tui-core.git", exact: "1.0.0-alpha.13"),
  ],
  targets: [
    .executableTarget(
      name: "HistorySearch",
      dependencies: [.product(name: "SwiftTUICLI", package: "swift-tui")]
    ),
    .testTarget(
      name: "HistorySearchTests",
      dependencies: [
        "HistorySearch",
        .product(name: "SwiftTUITestSupport", package: "swift-tui-core"),
      ]
    ),
  ],
  swiftLanguageModes: [.v6]
)
