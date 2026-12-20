import Layouts
import SwiftTUI

private enum LayoutBackKey: FocusedValueKey {
  typealias Value = @MainActor @Sendable () -> Void
}

extension FocusedValues {
  var backToLayoutPicker: (@MainActor @Sendable () -> Void)? {
    get { self[LayoutBackKey.self] }
    set { self[LayoutBackKey.self] = newValue }
  }
}

/// Publishes the picker action while this detail is visible. Layouts with
/// a sheet or alert retain Escape for dismissing their own presentation.
struct LayoutDetailHost: View {
  let entry: LayoutEntry
  let onBack: @MainActor @Sendable () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      entry.makeView()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      Divider()
      Text("⌃B back  ·  ⌃C quit  ·  \(entry.category.rawValue) / \(entry.title)")
        .foregroundStyle(.muted)
        .padding(.horizontal, 1)
    }
    .focusedSceneValue(\.backToLayoutPicker, onBack)
  }
}
