import SwiftTUIRuntime

/// Each inset border draws in the padding immediately inside it. The
/// inner single stroke encloses the content and the outer double stroke
/// encloses the inner ring.
public struct NestedBorderOrdering: View {
  public init() {}

  public var body: some View {
    VStack(alignment: .leading, spacing: 1) {
      Text("Nested border ordering").foregroundStyle(.muted)
      Text("X")
        .padding(1)
        .border(style: .single)
        .padding(1)
        .border(style: .double)
    }
    .padding(1)
  }
}
