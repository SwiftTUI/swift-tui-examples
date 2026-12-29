import SwiftTUI
import Testing

@testable import GalleryDemoViews

@MainActor
struct GlyphsTabTests {
  @Test func allPagesShowCodeAtEveryTier() {
    let code: [GlyphsTab.Page: String] = [
      .frames: "dashedDouble", .patterns: "hatchForward", .metrics: "progressViewStyle",
      .controls: "toggleStyle", .depth: "bevel", .images: "LinearGradient",
    ]
    for page in GlyphsTab.Page.allCases {
      for tier in GlyphTier.allCases {
        let size = CellSize(width: 92, height: 32)
        var env = EnvironmentValues()
        env.terminalSize = size
        let result = DefaultRenderer().render(
          GlyphsTab(page: page, tier: tier),
          context: .init(
            identity: Identity(components: [.named("Glyphs")]), environmentValues: env),
          proposal: .init(width: size.width, height: size.height))
        let text = result.rasterSurface.lines.joined(separator: "\n")
        #expect(text.contains(page.rawValue))
        #expect(text.contains(tier.rawValue))
        #expect(text.contains(code[page] ?? "missing"))
      }
    }
  }
}
