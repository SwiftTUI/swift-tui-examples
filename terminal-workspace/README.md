# Terminal Workspace

> A first-class terminal multiplexer surface: tabbed, split-pane shell sessions with active-pane chrome, a command palette, and persisted layout. It shows how a full workspace UI is composed and how it survives restarts. Runs in the terminal.

## Run

```bash
swiftly run swift run --package-path terminal-workspace terminal-workspace
```

## Demonstrates

- The example-owned `TerminalWorkspace` module provides a terminal workspace
  with tabs and split panes, built on the framework's public
  `SwiftTUITerminalView` embedding surface. Apps that want a workspace layer can
  vendor `Sources/TerminalWorkspace` directly. Add
  `.keyCommands { TerminalWorkspaceCommands() }` to the scene that hosts
  `TerminalWorkspaceView`. The view supplies the actions through
  `.focusedSceneValue`.
- Retained terminal sessions have visible active-pane controls and a `Ctrl+K`
  command palette. The palette controls focus, splits, zoom, and the pane
  lifecycle. A custom `PaletteStyle` supplies the workspace header, substring
  filter, and Cancel button; `paletteCommand` contributions and `paletteSheet`
  retain framework-owned activation and dismissal.
- The example writes layout and command metadata to
  `~/.swift-tui-terminal-workspace.json`. It restores this data at launch.

## Persistence

The example persists layout and command metadata to
`~/.swift-tui-terminal-workspace.json`. It restores new processes at launch.
It does not support process detach and reattach.

## Controls

| Key | Action |
| --- | --- |
| `Ctrl+K` | Command palette |
| `Alt+H/J/K/L` or `Alt+Arrow` | Move focus |
| `Alt+V` | Split the focused pane right |
| `Alt+S` | Split the focused pane down |
| `Alt+T` | Create a new shell tab |
| `Alt+Z` | Zoom or unzoom the focused pane |
| `Alt+X` | Close the focused pane |

## Test

```bash
swiftly run swift test --package-path terminal-workspace
```

The tests cover the initial layout, pane identifiers and retained sessions.
They also open the palette with Ctrl+K, filter its rows and activate a command.

## See also

- [DocC reference](https://swifttui.sh/docs/documentation/): the `SwiftTUITerminalView` embedding surface the workspace layer builds on.
