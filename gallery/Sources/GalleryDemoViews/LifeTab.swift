import Observation
import SwiftTUIRuntime

/// Conway's Game of Life, rendered through SwiftTUI at three zoom
/// levels and editable by tap or click-and-drag.
///
/// **Zoom modes** (most → least dense):
///   - braille (8×): 2×4 game cells per terminal cell, Unicode required
///   - half-cell (2×): 1×2 game cells per terminal cell, Unicode required
///   - square (1×): 1 game cell per pair of terminal cells (always available)
///
/// **Interactivity**:
///   - tap: toggles the cell under the pointer
///   - drag: paints every cell touched along the drag path with the
///     opposite of the starting cell's state. So starting on an alive
///     cell erases; starting on a dead cell stamps.
///
/// The picker, board geometry and pointer mapping share one effective zoom.
/// A change of host capabilities preserves the preferred zoom.
///
/// **State shape**: game state lives in an `@Observable` model so the
/// auto-tick's `grid` writes invalidate only the views that *read* the
/// grid (the header's counters and the board). Holding the grid as
/// `@State` on `LifeTab` itself would invalidate the tab's own identity
/// every generation, pulling the whole scene — controls included — into
/// every tick's recompute cone and defeating subtree reuse.
///
/// The model is *owned above* the tab (``GalleryView`` holds it in `@State`)
/// and passed in: `TabView` archives a dormant tab's value-only state and
/// tears the rest down, and a class instance is not archivable — a tab-owned
/// model would restart the game on every return to the tab and the runtime
/// would report `tab.dormantStateUnsupportedValue` on every departure.
public struct LifeTab: View {
  private let model: LifeModel
  @Environment(\.glyphTier) private var tier

  /// The gallery composes the tab from inside this module (the model type is
  /// internal); the owning view passes the model it holds in `@State`.
  init(model: LifeModel) {
    self.model = model
  }

  public var body: some View {
    let zoom = model.zoom.resolved(for: tier)
    VStack(alignment: .leading, spacing: 0) {
      LifeHeader(model: model, zoom: zoom)
      Divider()
      LifeBoard(model: model, zoom: zoom)
      Divider()
      LifeControls(model: model, tier: tier)
    }
    .task(id: AutoTickKey(running: model.isRunning, intervalMs: Int(model.tickIntervalMs))) {
      @MainActor in
      await model.runAutoTick()
    }
  }
}

// MARK: - Model

/// Game, tick, and zoom state. `@Observable` so invalidation is
/// per-reader: `grid.step()` reaches the header counters and the board,
/// never the controls row or the tab shell.
@Observable
@MainActor
final class LifeModel {
  // Game state
  var grid = LifeGrid()
  var didSeedDefault = false
  var lastFitWidth: Int = 0
  var lastFitHeight: Int = 0

  // Auto-tick state
  var isRunning: Bool = true
  var tickIntervalMs: Double = 200

  // Zoom & rendering
  var zoom: LifeZoom = .halfCell

  // Drag-paint state. `paintMode` is `nil` while idle and latches to
  // either `true` (stamp alive) or `false` (erase) on the first touch
  // of a drag. The set tracks already-stamped game cells across the
  // drag so traversing the same cell does not re-toggle it.
  var paintMode: Bool? = nil
  var stampedCells: Set<Int> = []

  func fit(width: Int, height: Int) {
    guard width != lastFitWidth || height != lastFitHeight else { return }
    grid.resize(width: width, height: height)
    lastFitWidth = width
    lastFitHeight = height
    if !didSeedDefault {
      didSeedDefault = true
      grid.seedDefault()
    }
  }

  // MARK: Drag painting

  func handlePaint(at point: Point, zoom: LifeZoom, gridSize: (width: Int, height: Int)) {
    guard let cell = zoom.gameCell(at: point, gridSize: gridSize) else { return }
    let index = cell.y * LifeGrid.maxWidth + cell.x

    if paintMode == nil {
      // First touch of this drag — latch the paint mode to the inverse
      // of the starting cell so dragging from an alive cell erases and
      // dragging from a dead cell stamps.
      paintMode = !grid.at(cell.x, cell.y)
    }

    // Skip cells already stamped during this drag.
    guard !stampedCells.contains(index) else { return }
    stampedCells.insert(index)

    if let mode = paintMode {
      grid.set(cell.x, cell.y, mode)
    }
  }

  // MARK: Auto-tick loop

  func runAutoTick() async {
    guard isRunning else { return }
    let intervalNs = UInt64(max(20.0, tickIntervalMs)) * 1_000_000

    while !Task.isCancelled, isRunning {
      try? await Task.sleep(nanoseconds: intervalNs)
      guard !Task.isCancelled, isRunning else { return }
      grid.step()
    }
  }
}

// MARK: - Header

private struct LifeHeader: View {
  let model: LifeModel
  let zoom: LifeZoom

  var body: some View {
    HStack(spacing: 1) {
      Text("Conway's Life").bold()
      Text("·").foregroundStyle(.separator)
      Text("\(model.grid.population) live").foregroundStyle(.muted)
      Text("·").foregroundStyle(.separator)
      Text("gen \(model.grid.generation)").foregroundStyle(.muted)
      Spacer()
      Text(zoom.label).foregroundStyle(.tint)
    }
    .padding(.horizontal, 1)
  }
}

// MARK: - Grid surface

private struct LifeBoard: View {
  let model: LifeModel
  let zoom: LifeZoom

  var body: some View {
    GeometryReader { proxy in
      let dims = zoom.gridDimensions(for: proxy.size)
      let termSize = zoom.terminalSize(
        forGameWidth: dims.width, gameHeight: dims.height
      )
      let drawing = LifeDrawing(
        cells: LifeRenderer.snapshot(of: model.grid, width: dims.width, height: dims.height),
        width: dims.width,
        height: dims.height,
        zoom: zoom
      )

      Canvas(drawing, grid: zoom.canvasGrid)
        .foregroundStyle(.tint)
        .frame(width: termSize.width, height: termSize.height, alignment: .topLeading)
        .contentShape(
          CellRect(
            origin: .init(x: 0, y: 0),
            size: proxy.size
          )
        )
        .gesture(
          DragGesture(minimumDistance: 0)
            .onChanged { value in
              model.handlePaint(at: value.location, zoom: zoom, gridSize: dims)
            }
            .onEnded { _ in
              model.paintMode = nil
              model.stampedCells.removeAll(keepingCapacity: true)
            }
        )
        .onAppear {
          model.fit(width: dims.width, height: dims.height)
        }
        .onChange(of: zoom) { _, _ in
          model.paintMode = nil
          model.stampedCells.removeAll(keepingCapacity: true)
        }
        .onChange(of: CellSize(width: dims.width, height: dims.height)) { _, size in
          model.fit(width: size.width, height: size.height)
        }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}

// MARK: - Controls

private struct LifeControls: View {
  let model: LifeModel
  let tier: GlyphTier

  var body: some View {
    HStack(spacing: 2) {
      Button(model.isRunning ? "Pause" : "Play") {
        model.isRunning.toggle()
      }
      .buttonStyle(.borderedProminent)

      Button("Step") {
        model.grid.step()
      }
      .disabled(model.isRunning)

      Button("Random") {
        model.grid.randomize()
      }

      Button("Clear") {
        model.grid.clear()
      }

      Spacer()

      Picker(
        "Zoom",
        selection: Binding(
          get: { model.zoom.resolved(for: tier) },
          set: { model.zoom = $0 }
        )
      ) {
        ForEach(LifeZoom.choices(for: tier), id: \.self) { level in
          Text(level.label).tag(level)
        }
      }
    }
    .focusSection()
    .padding(.horizontal, 1)
  }
}

// MARK: - Auto-tick key

/// `.task(id:)` re-runs the body when this key changes, so flipping
/// `isRunning` or `tickIntervalMs` cleanly cancels the prior loop and
/// starts a fresh one. Sendable so it satisfies the `id`'s
/// `Equatable + Sendable` constraint under strict concurrency.
private struct AutoTickKey: Hashable, Sendable {
  let running: Bool
  let intervalMs: Int
}
