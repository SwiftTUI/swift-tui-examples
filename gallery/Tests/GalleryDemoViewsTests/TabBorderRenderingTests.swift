import SwiftTUI
import Testing

@testable import GalleryDemoViews

@MainActor
@Suite
struct TabBorderRenderingTests {
  // At 80 × 28 the counter has two cells of outer padding. Its rounded
  // buttons have their own frames and must never satisfy the card check.
  @Test("The counter's outer card draws a square separator frame")
  func counterCard() throws {
    let separator = try #require(
      render(Text("X").foregroundStyle(.separator)).cells.first?.first?.style?.foregroundColor)
    try checkFrame(render(CounterTab()), columns: 2...37, rows: 2...22, color: separator)
  }

  // The display has four rows of content and one inset border cell on
  // every side. Nothing in the keypad belongs to this rectangle.
  @Test("The calculator display has a black frame above the keypad")
  func calculatorDisplay() throws {
    try checkFrame(render(CalculatorTab()), columns: 24...54, rows: 3...8, color: .black)
  }

  private func render(_ content: some View) -> RasterSurface {
    let size = CellSize(width: 80, height: 28)
    var environment = EnvironmentValues()
    environment.terminalSize = size
    return DefaultRenderer().render(
      content,
      context: .init(
        identity: Identity(components: [.named("TabFrame")]),
        environmentValues: environment
      ),
      proposal: .init(width: size.width, height: size.height)
    ).rasterSurface
  }

  private func checkFrame(
    _ surface: RasterSurface, columns: ClosedRange<Int>, rows: ClosedRange<Int>, color: Color
  ) throws {
    let cells = surface.cells
    try #require(cells.indices.contains(rows.upperBound))
    for y in rows {
      try #require(cells[y].indices.contains(columns.upperBound))
      let row = cells[y][columns]
      if y == rows.lowerBound || y == rows.upperBound {
        let top = y == rows.lowerBound
        let edge = String(repeating: "─", count: columns.count - 2)
        let expected = top ? "┌\(edge)┐" : "└\(edge)┘"
        try #require(String(row.map(\.character)) == expected)
        #expect(row.allSatisfy { $0.style?.foregroundColor == color })
      } else {
        for x in [columns.lowerBound, columns.upperBound] {
          #expect(row[x].character == "│")
          #expect(row[x].style?.foregroundColor == color)
        }
      }
    }
  }
}
