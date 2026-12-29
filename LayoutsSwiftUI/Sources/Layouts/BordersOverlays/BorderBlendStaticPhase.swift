import SwiftUI

/// Two angular gradients share a palette and differ by half a turn.
/// The terminal example uses a conic gradient on each rounded border.
public struct BorderBlendStaticPhase: View {
  public init() {}

  private static let palette: [Color] = [.red, .yellow, .green, .cyan]

  public var body: some View {
    VStack(alignment: .leading, spacing: cell(1)) {
      Text("Border blend static phase").foregroundStyle(.secondary)
      HStack(alignment: .top, spacing: cell(3)) {
        VStack(alignment: .leading, spacing: 0) {
          Text("phase 0.0").foregroundStyle(.secondary)
          Text("X")
            .padding(cell(2))
            .overlay(blendBorder(phase: 0.0))
        }
        VStack(alignment: .leading, spacing: 0) {
          Text("phase 0.5").foregroundStyle(.secondary)
          Text("X")
            .padding(cell(2))
            .overlay(blendBorder(phase: 0.5))
        }
      }
    }
    .padding(cell(1))
  }

  private func blendBorder(phase: Double) -> some View {
    let stops = Self.palette.enumerated().map { index, color in
      Gradient.Stop(
        color: color,
        location: (Double(index) / Double(Self.palette.count - 1) + phase)
          .truncatingRemainder(dividingBy: 1.0)
      )
    }
    return RoundedRectangle(cornerRadius: 4)
      .strokeBorder(
        AngularGradient(
          gradient: Gradient(stops: stops.sorted { $0.location < $1.location }),
          center: .center
        ),
        lineWidth: 1
      )
  }
}
