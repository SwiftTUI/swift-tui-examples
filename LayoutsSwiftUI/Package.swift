// swift-tools-version: 6.4

import PackageDescription

// The app renders the Apple SwiftUI reference catalog. The terminal package
// supplies the source-snippet plugin and its catalog for parity tests.
let package = Package(
  name: "layouts-swiftui-demo",
  platforms: [
    .macOS(.v15),
    .iOS(.v18),
  ],
  products: [
    .executable(
      name: "layouts-swiftui-demo",
      targets: ["SwiftUILayoutsApp"]
    ),
    .library(
      name: "SwiftUILayouts",
      targets: ["SwiftUILayouts"]
    ),
  ],
  dependencies: [
    .package(url: "https://github.com/JohnSundell/Splash.git", exact: "0.16.0"),
    .package(name: "layouts-demo", path: "../layouts"),
  ],
  targets: [
    .executableTarget(
      name: "SwiftUILayoutsApp",
      dependencies: [
        "SwiftUILayouts",
        .product(name: "Splash", package: "Splash"),
      ],
      path: "Sources/LayoutsApp"
    ),
    .target(
      name: "SwiftUILayouts",
      dependencies: [],
      path: "Sources/Layouts",
      plugins: [
        .plugin(name: "LayoutSourceSnippetPlugin", package: "layouts-demo")
      ]
    ),
    .testTarget(
      name: "LayoutsSwiftUITests",
      dependencies: [
        "SwiftUILayouts",
        .product(name: "Layouts", package: "layouts-demo"),
      ],
      path: "Tests/LayoutsSwiftUITests"
    ),
  ]
)
