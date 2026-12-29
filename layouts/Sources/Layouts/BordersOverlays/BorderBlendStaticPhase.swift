import SwiftTUIRuntime

/// The same conic gradient at two static angles, half a turn apart.
public struct BorderBlendStaticPhase: View {
  public init() {}

  public var body: some View {
    VStack(alignment: .leading, spacing: 1) {
      Text("Border blend static phase").foregroundStyle(.muted)
      HStack(alignment: .top, spacing: 3) {
        VStack(alignment: .leading, spacing: 0) {
          Text("phase 0.0").foregroundStyle(.muted)
          Text("X")
            .padding(2)
            .border(
              .conicGradient(colors: [.red, .yellow, .green, .cyan], angle: .degrees(0)),
              style: .rounded
            )
        }
        VStack(alignment: .leading, spacing: 0) {
          Text("phase 0.5").foregroundStyle(.muted)
          Text("X")
            .padding(2)
            .border(
              .conicGradient(colors: [.red, .yellow, .green, .cyan], angle: .degrees(180)),
              style: .rounded
            )
        }
      }
    }
    .padding(1)
  }
}
