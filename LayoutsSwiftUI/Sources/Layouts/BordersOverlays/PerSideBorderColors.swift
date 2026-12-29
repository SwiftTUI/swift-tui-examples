import SwiftUI

/// Four overlays color the edges of one rectangle. The terminal example
/// stacks four heavy border strokes over the same padded content.
public struct PerSideBorderColors: View {
  public init() {}

  public var body: some View {
    VStack(alignment: .leading, spacing: cell(1)) {
      Text("Per-side border colors").foregroundStyle(.secondary)
      Text("X")
        .padding(cell(2))
        .overlay(alignment: .top) {
          Rectangle().fill(Color.red).frame(height: cell(1))
        }
        .overlay(alignment: .trailing) {
          Rectangle().fill(Color.yellow).frame(width: cell(1))
        }
        .overlay(alignment: .bottom) {
          Rectangle().fill(Color.green).frame(height: cell(1))
        }
        .overlay(alignment: .leading) {
          Rectangle().fill(Color.blue).frame(width: cell(1))
        }
    }
    .padding(cell(1))
  }
}
