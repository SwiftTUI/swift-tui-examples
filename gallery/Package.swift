// swift-tools-version: 6.4

import PackageDescription

let package = Package(
  name: "gallery-demo",
  platforms: [
    .macOS(.v15),
    .iOS(.v18),
  ],
  products: [
    .executable(
      name: "gallery-demo",
      targets: ["GalleryDemo"]
    ),
    .library(
      name: "GalleryDemoViews",
      targets: ["GalleryDemoViews"]
    ),
  ],
  dependencies: [
    .package(url: "https://github.com/SwiftTUI/swift-tui.git", exact: "1.0.0-alpha.12"),
    .package(url: "https://github.com/SwiftTUI/swift-tui-core.git", exact: "1.0.0-alpha.13"),
    .package(
      url: "https://github.com/SwiftTUI/swift-tui-charts.git", exact: "1.0.0-alpha.12"),
    .package(url: "https://github.com/SwiftTUI/swift-tui-effects.git", exact: "1.0.0-alpha.12"),
  ],
  targets: [
    .executableTarget(
      name: "GalleryDemo",
      dependencies: [
        "GalleryDemoViews",
        .product(name: "SwiftTUI", package: "swift-tui"),
      ]
    ),
    .target(
      name: "GalleryDemoViews",
      dependencies: [
        .product(name: "SwiftTUIRuntime", package: "swift-tui-core"),
        .product(name: "SwiftTUIAnimatedImage", package: "swift-tui-core"),
        .product(name: "SwiftTUICharts", package: "swift-tui-charts"),
        .product(name: "SwiftTUIEffects", package: "swift-tui-effects"),
      ]
    ),
    .testTarget(
      name: "GalleryDemoViewsTests",
      dependencies: [
        "GalleryDemoViews",
        .product(name: "SwiftTUI", package: "swift-tui"),
        .product(name: "SwiftTUIAnimatedImage", package: "swift-tui-core"),
        .product(name: "SwiftTUIProfiling", package: "swift-tui-core"),
        .product(name: "SwiftTUIRuntime", package: "swift-tui-core"),
        .product(name: "SwiftTUITestSupport", package: "swift-tui-core"),
      ],
      resources: [.copy("Fixtures")]
    ),
  ]
)
