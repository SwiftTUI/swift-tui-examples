import SwiftTUICharts
import SwiftTUIEffects
import SwiftTUIRuntime

/// An interactive catalogue. The tier override encloses the sample and its
/// measurement so a portable label can take more than one cell.
struct GlyphsTab: View {
  enum Page: String, CaseIterable {
    case frames = "Frames"
    case patterns = "Patterns"
    case metrics = "Metrics"
    case controls = "Controls"
    case depth = "Depth"
    case images = "Images"
  }

  @State private var page: Page
  @State private var tier: GlyphTier
  @State private var showCode = true
  @State private var enabled = true

  init(page: Page = .frames, tier: GlyphTier = .standard) {
    _page = State(initialValue: page)
    _tier = State(initialValue: tier)
  }

  private static let codeKey = KeyPress(.character("g"), modifiers: .ctrl)

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      MenuBar([
        .init(
          "Samples",
          commands: Page.allCases.map { choice in
            .init(choice.rawValue, isChecked: page == choice) { page = choice }
          }),
        .init(
          "View",
          commands: [
            .init("Show code", isChecked: showCode, chord: Self.codeKey) { showCode.toggle() }
          ]),
      ])
      Picker("Tier", selection: $tier) {
        ForEach(GlyphTier.allCases, id: \.self) { level in Text(level.rawValue).tag(level) }
      }.pickerStyle(.compactSegmented)
      ScrollView {
        VStack(alignment: .leading, spacing: 1) {
          switch page {
          case .frames: frames
          case .patterns: patterns
          case .metrics: metrics
          case .controls: controls
          case .depth: depth
          case .images: images
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .environment(\.glyphTier, tier)
      }
      StatusBar {
        Text(page.rawValue).bold()
      } middle: {
        PageIndicator(count: Page.allCases.count, current: Page.allCases.firstIndex(of: page) ?? 0)
      } trailing: {
        Text(tier.rawValue)
      }
      KeyHintBar([
        KeyHint(.init(.return), "Open menu"),
        KeyHint(.init(.escape), "Close"),
        KeyHint(Self.codeKey, "Show code", priority: 1),
      ])
    }
    .onKeyPress(Self.codeKey.key, modifiers: Self.codeKey.modifiers) { _ in
      showCode.toggle()
      return .handled
    }
  }

  private func sample<Content: View>(_ code: String, @ViewBuilder content: () -> Content)
    -> some View
  {
    VStack(alignment: .leading, spacing: 0) {
      if showCode { Text(code).foregroundStyle(.muted) }
      content()
    }
  }

  private static let borders: [(String, BorderSet)] = [
    ("dashedDouble", .dashedDouble), ("dashedTriple", .dashedTriple),
    ("dashedQuadruple", .dashedQuadruple), ("dashedDoubleHeavy", .dashedDoubleHeavy),
    ("dashedTripleHeavy", .dashedTripleHeavy), ("dashedQuadrupleHeavy", .dashedQuadrupleHeavy),
    ("reinforced", .reinforced), ("thick", .thick), ("hairline", .hairline),
    ("hairlineOuter", .hairlineOuter), ("quarter", .quarter),
  ]

  private var frames: some View {
    Group {
      ForEach(Self.borders.indices, id: \.self) { index in
        let (name, set) = Self.borders[index]
        sample(
          "Text(\"\(name)\").padding(1).background(Color.blue).border(.white, style: .init(borderSet: .\(name)))"
        ) {
          Text(name).padding(1).background(Color.blue).border(.white, style: .init(borderSet: set))
        }
      }
      sample(
        ".border(.blue, style: .init(borderSet: .cardPadding), placement: .outset, sides: [.top, .bottom])"
      ) {
        Text("Card").background(Color.blue)
          .border(
            Color.blue, style: .init(borderSet: .cardPadding), placement: .outset,
            sides: [.top, .bottom])
      }
      sample(".border(style: .init(borderSet: .accentBar), placement: .outset, sides: .leading)") {
        Text("Selected").border(
          style: .init(borderSet: .accentBar), placement: .outset, sides: .leading)
      }
      sample(".borderLabel(style: .tees) { Text(\"Build\") }") {
        Text("Compiling sources").padding(1).borderLabel(style: .tees) { Text("Build") }
      }
    }
  }

  private static let tiles: [(String, TileStyle.Pattern)] = [
    ("hatchForward", .hatchForward), ("hatchBackward", .hatchBackward), ("crosshatch", .crosshatch),
    ("diamond", .diamond), ("horizontalLines", .horizontalLines), ("verticalLines", .verticalLines),
    ("grid", .grid),
  ]

  private var patterns: some View {
    ForEach(Self.tiles.indices, id: \.self) { index in
      let (name, pattern) = Self.tiles[index]
      sample("Rectangle().fill(TileStyle(.\(name), foreground: .blue))") {
        Rectangle().fill(TileStyle(pattern, foreground: .blue)).frame(width: 26, height: 3)
      }
    }
  }

  private var metrics: some View {
    Group {
      sample("ProgressView(value: 0.62).progressViewStyle(.thin)") {
        ProgressView(value: 0.62).progressViewStyle(.thin)
      }
      sample("ProgressView(value: 0.62).progressViewStyle(.gradient)") {
        ProgressView(value: 0.62).progressViewStyle(.gradient)
      }
      sample("Gauge(value: 0.7) { Text(\"Buffer\") }.gaugeStyle(.accessoryCircular)") {
        Gauge(value: 0.7) { Text("Buffer") }.gaugeStyle(.accessoryCircular)
      }
      sample("Sparkline(values: [0, 4, 2, 5, 1, 3], height: 3)") {
        Sparkline(values: [0, 4, 2, 5, 1, 3], height: 3)
      }
      sample("TextFigure(\"12:45\", font: .digits)") {
        TextFigure("12:45", font: .digits)
      }
    }
  }

  private var controls: some View {
    Group {
      sample("Toggle(\"Updates\", isOn: $enabled).toggleStyle(.switch)") {
        Toggle("Updates", isOn: $enabled).toggleStyle(.switch)
      }
      sample("Breadcrumb([\"Home\", \"Builds\", \"Today\"])") {
        Breadcrumb(["Home", "Builds", "Today"])
      }
      sample("Text(\"Inbox\").badge(3)") { Text("Inbox").badge(3) }
      sample("ChecklistRow(\"Tests\", status: .done)") { ChecklistRow("Tests", status: .done) }
      sample("TranscriptRow(\"Ready\", kind: .result, streaming: true)") {
        TranscriptRow("Ready", kind: .result, streaming: true)
      }
      sample("Text(\"Loading\").redacted(reason: .placeholder).shimmer()") {
        Text("Loading").redacted(reason: .placeholder).shimmer()
      }
    }
  }

  private var depth: some View {
    Group {
      sample(".padding(1).background(Color.blue).bevel(.blue)") {
        Text("Raised").padding(1).background(Color.blue).bevel(.blue)
      }
      sample(".shadow(.dimmed)") { shadowCard(.dimmed) }
      sample(".shadow(.halfBlock)") { shadowCard(.halfBlock) }
      sample(".shadow(.shade(.light))") { shadowCard(.shade(.light)) }
    }
  }

  private func shadowCard(_ shadow: CellShadow) -> some View {
    Text("Panel").padding(1).background(Color.blue).shadow(shadow)
      .padding(2).background(Color.white)
  }

  private var images: some View {
    let pixels: [Color?] = (0..<128).map { index in
      (index / 16 + index % 16) % 5 < 2 ? Color.blue : Color.white
    }
    return Group {
      sample(
        "Rectangle().fill(LinearGradient(colors: [.blue, .white], startPoint: .top, endPoint: .bottom))"
      ) {
        Rectangle().fill(
          LinearGradient(colors: [.blue, .white], startPoint: .top, endPoint: .bottom)
        )
        .frame(width: 26, height: 5)
      }
      sample("Canvas.pixelGrid(width: 16, height: 8, pixels: pixels, mode: .quadrant)") {
        Canvas.pixelGrid(width: 16, height: 8, pixels: pixels, mode: .quadrant)
      }
      sample("Canvas.pixelGrid(width: 16, height: 8, pixels: pixels, mode: .octant)") {
        Canvas.pixelGrid(width: 16, height: 8, pixels: pixels, mode: .octant)
      }
    }
  }
}
