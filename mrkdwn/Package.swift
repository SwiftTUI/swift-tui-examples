// swift-tools-version: 6.4

import PackageDescription

let swiftSettings: [SwiftSetting] = [
  .strictMemorySafety(),
  .defaultIsolation(.none),
  .enableUpcomingFeature("ExistentialAny"),
  .enableUpcomingFeature("InternalImportsByDefault"),
  .enableUpcomingFeature("MemberImportVisibility"),
  .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
]

let package = Package(
  name: "mrkdwn",
  platforms: [
    .macOS(.v15)
  ],
  products: [
    .library(name: "Mrkdwn", targets: ["Mrkdwn"]),
    .executable(name: "mrkdwn", targets: ["MrkdwnCommand"]),
  ],
  dependencies: [
    .package(
      url: "https://github.com/SwiftTUI/swift-tui.git",
      exact: "1.0.0-alpha.12"
    ),
    .package(
      url: "https://github.com/SwiftTUI/swift-tui-core.git",
      exact: "1.0.0-alpha.13"
    ),
    .package(
      url: "https://github.com/swiftlang/swift-markdown.git",
      .upToNextMinor(from: "0.8.0")
    ),
  ],
  targets: [
    .target(
      name: "Mrkdwn",
      dependencies: [
        .product(name: "SwiftTUI", package: "swift-tui"),
        .product(name: "Markdown", package: "swift-markdown"),
      ],
      swiftSettings: swiftSettings
    ),
    .executableTarget(
      name: "MrkdwnCommand",
      dependencies: [
        "Mrkdwn",
        .product(name: "SwiftTUI", package: "swift-tui"),
        .product(name: "SwiftTUICLI", package: "swift-tui"),
        .product(name: "SwiftTUIProfiling", package: "swift-tui-core"),
      ],
      swiftSettings: swiftSettings
    ),
    .testTarget(
      name: "MrkdwnTests",
      dependencies: [
        "Mrkdwn",
        .product(name: "SwiftTUI", package: "swift-tui"),
        .product(name: "SwiftTUITestSupport", package: "swift-tui-core"),
      ],
      resources: [.copy("Fixtures")],
      swiftSettings: swiftSettings
    ),
  ],
  swiftLanguageModes: [.v6]
)
