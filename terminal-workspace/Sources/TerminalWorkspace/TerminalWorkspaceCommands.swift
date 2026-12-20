public import SwiftTUIRuntime

/// The mounted workspace supplies actions for its current panes and geometry.
/// A presented palette has its own focus context and hides these shortcuts.
public struct TerminalWorkspaceCommands: KeyCommands {
  @FocusedValue(\.workspaceActions) private var actions

  public init() {}

  public var body: some KeyCommands {
    if let actions {
      KeyCommand(
        "Command palette", key: .character("k"), modifiers: .ctrl, action: actions.showPalette)
      for (direction, key, arrow) in Self.navigation {
        KeyCommand("Focus \(direction)", key: .character(key), modifiers: .alt) {
          actions.focus(direction)
        }
        KeyCommand("Focus \(direction)", key: arrow, modifiers: .alt) {
          actions.focus(direction)
        }
      }
      KeyCommand("Split right", key: .character("v"), modifiers: .alt) {
        actions.split(.horizontal)
      }
      KeyCommand("Split down", key: .character("s"), modifiers: .alt) { actions.split(.vertical) }
      KeyCommand("New shell pane", key: .character("n"), modifiers: .alt) {
        actions.split(.horizontal)
      }
      KeyCommand("New tab", key: .character("t"), modifiers: .alt, action: actions.newTab)
      KeyCommand("Zoom pane", key: .character("z"), modifiers: .alt, action: actions.toggleZoom)
      KeyCommand(
        "Close pane", key: .character("x"), modifiers: .alt,
        isEnabled: actions.canClose, action: actions.close)
    }
  }

  private static let navigation: [(TerminalWorkspaceDirection, Character, Key)] = [
    (.left, "h", .arrowLeft), (.down, "j", .arrowDown),
    (.up, "k", .arrowUp), (.right, "l", .arrowRight),
  ]
}

struct WorkspaceActions: Sendable {
  let showPalette: @MainActor @Sendable () -> Void
  let focus: @MainActor @Sendable (TerminalWorkspaceDirection) -> Void
  let split: @MainActor @Sendable (TerminalSplitAxis) -> Void
  let newTab: @MainActor @Sendable () -> Void
  let toggleZoom: @MainActor @Sendable () -> Void
  let canClose: Bool
  let close: @MainActor @Sendable () -> Void
}

private enum WorkspaceActionsKey: FocusedValueKey { typealias Value = WorkspaceActions }

extension FocusedValues {
  var workspaceActions: WorkspaceActions? {
    get { self[WorkspaceActionsKey.self] }
    set { self[WorkspaceActionsKey.self] = newValue }
  }
}
