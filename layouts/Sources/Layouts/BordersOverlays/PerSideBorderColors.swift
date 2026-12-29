import SwiftTUIRuntime

/// Four inset strokes share one rectangle. Their ends join into heavy
/// corners, and the sides retain their individual foreground colors.
public struct PerSideBorderColors: View {
  public init() {}

  public var body: some View {
    VStack(alignment: .leading, spacing: 1) {
      Text("Per-side border colors").foregroundStyle(.muted)
      Text("X")
        .padding(2)
        .border(.red, style: .heavy, sides: .top)
        .border(.yellow, style: .heavy, sides: .trailing)
        .border(.green, style: .heavy, sides: .bottom)
        .border(.blue, style: .heavy, sides: .leading)
    }
    .padding(1)
  }
}
