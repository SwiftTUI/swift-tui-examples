import Dispatch
@_spi(Launch) @_spi(Testing) import SwiftTUI
@_spi(Testing) import SwiftTUITestSupport
import Synchronization
import Testing

@testable import GalleryDemoViews
@testable import SwiftTUICore
@_spi(Testing) @testable import SwiftTUIRuntime

#if canImport(Darwin)
  import Darwin
#elseif canImport(Glibc)
  import Glibc
#endif

@MainActor
@Suite(.serialized)
struct GalleryTabSwitchTests {
  @Test("PTY readable source delivers bytes and awaits repeated cancellation")
  func ptyReadableSourceDeliversAndCancels() async throws {
    let pty = try #require(Self.makePseudoTerminal(size: CellSize(width: 80, height: 24)))
    defer {
      _ = close(pty.master)
      _ = close(pty.slave)
    }
    let source = PTYReadableSource(fileDescriptor: pty.master, timeoutNanoseconds: 5_000_000_000)
    try Self.writeAllBytes(Array("ready".utf8), to: pty.slave)
    var events = source.events.makeAsyncIterator()
    let event: Void? = await events.next()
    #expect(event != nil)
    async let first: Void = source.cancel()
    async let second: Void = source.cancel()
    _ = await (first, second)
    await source.cancel()
  }

  @Test("gallery tabs collapse into the overflow trigger instead of ellipsizing")
  func galleryTabsCollapseIntoOverflowTrigger() {
    var env = EnvironmentValues()
    env.terminalSize = .init(width: 80, height: 24)

    let artifacts = DefaultRenderer().render(
      GalleryView(),
      context: .init(
        identity: Identity(components: [.named("GalleryTabOverflowSurfaceTest")]),
        environmentValues: env
      ),
      proposal: .init(width: 40, height: 24)
    )

    let surface = artifacts.rasterSurface.lines.prefix(3).joined(separator: "\n")
    #expect(surface.contains("▾"))
    #expect(surface.contains("…") == false)
  }

  @Test("Scene commands move between the two editors and leave both when focus moves away")
  func galleryEditorCommandsTrackFocus() throws {
    let harness = try RunLoopTestHarness(
      size: .init(width: 100, height: 32), keyCommands: GalleryView.keyCommands
    ) { GalleryView(initialTab: .focusContext) }
    defer { harness.shutdown() }

    let first = try #require(Self.centerOfText("Coverage matrix", in: harness.frame))
    try harness.send(.init(kind: .down(.primary), location: first))
    try harness.send(.init(kind: .up(.primary), location: first))
    try harness.press(.init(.functionKey(6)))
    #expect(harness.lines.contains { $0.contains("Coverage matrix reviewed") })
    try harness.press(.init(.tab))
    try harness.press(.init(.functionKey(7)))
    #expect(harness.lines.contains { $0.contains("Focused test lane *") })
    #expect(!harness.lines.contains { $0.contains("Coverage matrix reviewed *") })
    try harness.press(.init(.tab))
    #expect(harness.lines.contains { $0.contains("Focused title") && $0.contains("none") })
    try harness.press(.init(.functionKey(6)))
    try harness.press(.init(.functionKey(7)))
    #expect(!harness.lines.contains { $0.contains("Focused test lane * reviewed") })
    #expect(!harness.lines.contains { $0.contains("Focused test lane * *") })
    try harness.press(.init(.character("k"), modifiers: .ctrl))
    #expect(harness.lines.contains { $0.contains("Filter commands") })
  }

  @Test("clicking a gallery tab switches tabs without crashing")
  func clickingGalleryTabSwitchesSelection() async throws {
    let terminalSize = CellSize(width: 80, height: 24)
    let rootIdentity = Identity(components: [.named("GalleryTabSwitchClickTest")])
    let todoClickCenter = try Self.centerOfText(
      "Todo",
      in: GalleryView(),
      terminalSize: terminalSize,
      rootIdentity: Identity(components: [
        .named("GalleryTabSwitchClickTest.BoundsProbe")
      ])
    )

    let host = GalleryTabSwitchRecordingHost(size: terminalSize)
    _ = try await Self.runHarness(
      host: host,
      terminalSize: terminalSize,
      events: [
        .mouse(.init(kind: .down(.primary), location: todoClickCenter)),
        .mouse(.init(kind: .up(.primary), location: todoClickCenter)),
      ],
      rootIdentity: rootIdentity,
      viewBuilder: { GalleryView() }
    )

    let lastPresented = try #require(host.lastPresentedSurface)
    let surface = lastPresented.lines.joined(separator: "\n")
    #expect(
      surface.contains("remaining"),
      "expected Todo tab content after clicking the Todo tab; surface was:\n\(surface)"
    )
  }

  @Test("deleting the top todo row does not switch the gallery back to Counter")
  func deletingTopTodoRowKeepsTodoSelected() async throws {
    let terminalSize = CellSize(width: 80, height: 24)
    let rootIdentity = Identity(components: [.named("GalleryTodoDeleteSelectionRegression")])
    let todoClickCenter = try Self.centerOfText(
      "Todo",
      in: GallerySelectionSeedHarness(initialSelection: .counter),
      terminalSize: terminalSize,
      rootIdentity: Identity(
        components: [.named("GalleryTodoDeleteSelectionRegression.TodoBoundsProbe")]
      )
    )
    let deleteClickCenter = try Self.centerOfText(
      "×",
      in: GallerySelectionSeedHarness(initialSelection: .todo),
      terminalSize: terminalSize,
      rootIdentity: Identity(
        components: [.named("GalleryTodoDeleteSelectionRegression.DeleteBoundsProbe")]
      ),
      chooseTopMost: true
    )

    let host = GalleryTabSwitchRecordingHost(size: terminalSize)
    _ = try await Self.runHarness(
      host: host,
      terminalSize: terminalSize,
      events: [
        .mouse(.init(kind: .down(.primary), location: todoClickCenter)),
        .mouse(.init(kind: .up(.primary), location: todoClickCenter)),
        .mouse(.init(kind: .down(.primary), location: deleteClickCenter)),
        .mouse(.init(kind: .up(.primary), location: deleteClickCenter)),
      ],
      rootIdentity: rootIdentity,
      viewBuilder: { GallerySelectionSeedHarness(initialSelection: .counter) }
    )

    let surface = try #require(host.lastPresentedSurface).lines.joined(separator: "\n")
    #expect(
      surface.contains("remaining"),
      "expected the Todo tab to stay selected after deleting the top row; surface was:\n\(surface)"
    )
  }

  @Test(
    "real terminal host stays on Todo after deleting the top todo row",
    .enabled(if: galleryRuntimeTestsEnabled, galleryRuntimeTestGateComment))
  func realTerminalHostDeletingTopTodoRowKeepsTodoVisible() async throws {
    let terminalSize = CellSize(width: 80, height: 24)
    let rootIdentity = Identity(components: [.named("GalleryTodoDeleteRealTerminalHost")])
    let todoClickCenter = try Self.centerOfText(
      "Todo",
      in: GallerySelectionSeedHarness(initialSelection: .counter),
      terminalSize: terminalSize,
      rootIdentity: Identity(components: [
        .named("GalleryTodoDeleteRealTerminalHost.TodoBoundsProbe")
      ])
    )
    let deleteClickCenter = try Self.centerOfText(
      "×",
      in: GallerySelectionSeedHarness(initialSelection: .todo),
      terminalSize: terminalSize,
      rootIdentity: Identity(
        components: [.named("GalleryTodoDeleteRealTerminalHost.DeleteBoundsProbe")]
      ),
      chooseTopMost: true
    )

    let pty = try #require(Self.makePseudoTerminal(size: terminalSize))
    defer {
      _ = close(pty.master)
      _ = close(pty.slave)
    }

    let host = POSIXTerminalHost(
      inputFileDescriptor: pty.slave,
      outputFileDescriptor: pty.slave,
      fallbackSize: terminalSize,
      capabilityProfile: .previewUnicode
    )
    let inputReader = InputReader(fileDescriptor: pty.slave)

    let runTask = Task {
      try await Self.runHarness(
        host: host,
        terminalInputReader: inputReader,
        terminalSize: terminalSize,
        rootIdentity: rootIdentity,
        viewBuilder: { GallerySelectionSeedHarness(initialSelection: .counter) }
      )
    }

    var screen = PTYVisibleScreen(size: terminalSize)

    let initialScreen = try await Self.waitForScreen(
      on: pty.master,
      screen: &screen
    ) { rendered in
      rendered.contains("Counter") && rendered.contains("Todo")
    }
    #expect(
      initialScreen.contains("Counter"),
      "expected the initial gallery frame to render; screen was:\n\(initialScreen)"
    )

    try Self.writeAllBytes(
      Self.sgrPrimaryClick(at: todoClickCenter),
      to: pty.master
    )

    let todoScreen = try await Self.waitForScreen(
      on: pty.master,
      screen: &screen
    ) { rendered in
      rendered.contains("remaining") && rendered.contains("Write docs")
    }
    #expect(
      todoScreen.contains("remaining"),
      "expected the Todo tab after clicking Todo; screen was:\n\(todoScreen)"
    )

    try Self.writeAllBytes(
      Self.sgrPrimaryClick(at: deleteClickCenter),
      to: pty.master
    )

    let afterDeleteScreen = try await Self.waitForScreen(
      on: pty.master,
      screen: &screen
    ) { rendered in
      rendered.contains("remaining") && !rendered.contains("Write docs")
    }

    let stableAfterDeleteScreen = try await Self.observeScreenWhileAbsent(
      on: pty.master,
      screen: &screen,
      timeoutNanoseconds: 400_000_000
    ) { rendered in
      rendered.contains("A SwiftUI-shaped terminal UI")
    }

    _ = close(pty.master)

    _ = try await runTask.value

    #expect(
      afterDeleteScreen.contains("remaining"),
      "expected the Todo tab to remain visible after deleting the top row; screen was:\n\(afterDeleteScreen)"
    )
    #expect(
      !afterDeleteScreen.contains("A SwiftUI-shaped terminal UI"),
      "expected not to snap back to the Counter tab; screen was:\n\(afterDeleteScreen)"
    )
    #expect(
      !stableAfterDeleteScreen.contains("A SwiftUI-shaped terminal UI"),
      "expected follow-up frames to stay on Todo after deleting the top row; screen was:\n\(stableAfterDeleteScreen)"
    )
    #expect(
      stableAfterDeleteScreen.contains("2 remaining"),
      "expected the deletion to persist across follow-up frames; screen was:\n\(stableAfterDeleteScreen)"
    )
  }

  @Test(
    "opening and dismissing the palette keeps Logo Breaker progress while selected",
    .enabled(if: galleryRuntimeTestsEnabled, galleryRuntimeTestGateComment))
  func paletteOpenAndDismissKeepsPhysicsProgress() async throws {
    let terminalSize = CellSize(width: 80, height: 24)
    let rootIdentity = Identity(components: [.named("GalleryPhysicsPaletteContinuity")])
    let view = GallerySelectionSeedHarness(initialSelection: .logo)
    let host = GalleryTabSwitchRecordingHost(size: terminalSize)
    let capture = GallerySurfaceCapture()

    let result = try await Self.runHarness(
      host: host,
      terminalInputReader: GalleryTabSwitchAwaitedInputReader(
        frameSignal: host.frameSignal,
        stageClock: host.stageClock,
        steps: [
          .awaitCondition {
            let surfaces = host.distinctSurfaces
            guard surfaces.count >= 2 else {
              return false
            }
            capture.initialPhysicsSurface = capture.initialPhysicsSurface ?? surfaces.first
            capture.prePaletteSurface = surfaces.last
            return capture.prePaletteSurface != capture.initialPhysicsSurface
          },
          .event(.key(KeyPress(.character("k"), modifiers: .ctrl))),
          .awaitCondition {
            let text = host.lastPresentedSurface?.lines.joined(separator: "\n") ?? ""
            return containsSeedHarnessPaletteSurface(text)
          },
          .event(.key(KeyPress(.escape, modifiers: []))),
          .awaitCondition {
            guard let surface = host.lastPresentedSurface else {
              return false
            }
            let text = surface.lines.joined(separator: "\n")
            guard !containsSeedHarnessPaletteSurface(text), !text.contains("palette sheet") else {
              return false
            }
            capture.postDismissSurface = surface
            return true
          },
          .event(.key(KeyPress(.character("c"), modifiers: .ctrl))),
        ]),
      terminalSize: terminalSize,
      rootIdentity: rootIdentity,
      viewBuilder: { view }
    )

    let initialPhysicsSurface = try #require(capture.initialPhysicsSurface)
    let prePaletteSurface = try #require(capture.prePaletteSurface)
    let postDismissSurface = try #require(capture.postDismissSurface)
    let postDismissText = postDismissSurface.lines.joined(separator: "\n")

    #expect(result.exitReason == .userExit(KeyPress(.character("c"), modifiers: .ctrl)))
    #expect(
      prePaletteSurface != initialPhysicsSurface,
      "expected fullscreen animation to advance before opening the palette"
    )
    #expect(
      postDismissSurface != initialPhysicsSurface,
      "dismissing the palette should not recreate Logo Breaker at its initial spawn frame"
    )
    #expect(
      !postDismissText.contains("A SwiftUI-shaped terminal UI"),
      "dismissing the palette should keep the Logo Breaker tab selected; surface was:\n\(postDismissText)"
    )
  }

  @Test(
    "selecting the gallery logo breaker tab starts its gravity loop",
    .enabled(if: galleryRuntimeTestsEnabled, galleryRuntimeTestGateComment))
  func selectingLogoBreakerTabStartsGravityLoop() async throws {
    let terminalSize = CellSize(width: 160, height: 24)
    let rootIdentity = Identity(components: [.named("GalleryPhysicsSelectionStartsLoop")])
    let view = GallerySelectionSeedHarness(initialSelection: .counter)
    let tabClickCenter = try Self.centerOfText(
      "Logo Breaker",
      in: view,
      terminalSize: terminalSize,
      rootIdentity: Identity(components: [
        .named("GalleryPhysicsSelectionStartsLoop.BoundsProbe")
      ])
    )
    let host = GalleryTabSwitchRecordingHost(size: terminalSize)
    let capture = GalleryPhysicsSelectionCapture()

    let result = try await Self.runHarness(
      host: host,
      terminalInputReader: GalleryTabSwitchAwaitedInputReader(
        frameSignal: host.frameSignal,
        stageClock: host.stageClock,
        steps: [
          .event(.mouse(.init(kind: .down(.primary), location: tabClickCenter))),
          .event(.mouse(.init(kind: .up(.primary), location: tabClickCenter))),
          .awaitCondition {
            guard let surface = host.lastPresentedSurface,
              Self.containsBrailleDrawing(surface)
            else {
              return false
            }
            capture.surfaceCountAtFirstPhysicsFrame = host.distinctSurfaces.count
            return true
          },
          .awaitCondition {
            host.distinctSurfaces.count >= capture.surfaceCountAtFirstPhysicsFrame + 2
          },
          .event(.key(KeyPress(.character("c"), modifiers: .ctrl))),
        ]),
      terminalSize: terminalSize,
      rootIdentity: rootIdentity,
      viewBuilder: { view }
    )

    #expect(result.exitReason == .userExit(KeyPress(.character("c"), modifiers: .ctrl)))

    let uniqueSurfaces = host.distinctSurfaces
    #expect(
      uniqueSurfaces.count >= capture.surfaceCountAtFirstPhysicsFrame + 2,
      "expected selecting the gallery Logo Breaker tab to start gravity-driven frames"
    )
  }

  @Test(
    "selecting the overflowed gallery logo breaker tab starts its gravity loop",
    .enabled(if: galleryRuntimeTestsEnabled, galleryRuntimeTestGateComment))
  func selectingOverflowedLogoBreakerTabStartsGravityLoop() async throws {
    let terminalSize = CellSize(width: 80, height: 24)
    let rootIdentity = Identity(components: [.named("GalleryOverflowPhysicsSelectionStartsLoop")])
    let view = GallerySelectionSeedHarness(initialSelection: .counter)
    let overflowTriggerCenter = try Self.centerOfText(
      "▾",
      in: view,
      terminalSize: terminalSize,
      rootIdentity: Identity(components: [
        .named("GalleryOverflowPhysicsSelectionStartsLoop.BoundsProbe")
      ])
    )
    let host = GalleryTabSwitchRecordingHost(size: terminalSize)
    let capture = GalleryPhysicsSelectionCapture()

    let result = try await Self.runHarness(
      host: host,
      terminalInputReader: GalleryTabSwitchAwaitedInputReader(
        frameSignal: host.frameSignal,
        stageClock: host.stageClock,
        steps: [
          .event(.mouse(.init(kind: .down(.primary), location: overflowTriggerCenter))),
          .event(.mouse(.init(kind: .up(.primary), location: overflowTriggerCenter))),
          .awaitCondition {
            guard let surface = host.lastPresentedSurface,
              let itemBounds = Self.boundsOfText("Logo Breaker", in: surface)
            else {
              return false
            }
            capture.overflowItemCenter = Self.centerPoint(of: itemBounds)
            return true
          },
          .eventFrom {
            .mouse(.init(kind: .down(.primary), location: capture.overflowItemCenter))
          },
          .eventFrom {
            .mouse(.init(kind: .up(.primary), location: capture.overflowItemCenter))
          },
          .awaitCondition {
            guard let surface = host.lastPresentedSurface,
              Self.containsBrailleDrawing(surface)
            else {
              return false
            }
            capture.surfaceCountAtFirstPhysicsFrame = host.distinctSurfaces.count
            return true
          },
          .awaitCondition {
            host.distinctSurfaces.count >= capture.surfaceCountAtFirstPhysicsFrame + 2
          },
          .event(.key(KeyPress(.character("c"), modifiers: .ctrl))),
        ]),
      terminalSize: terminalSize,
      rootIdentity: rootIdentity,
      viewBuilder: { view }
    )

    #expect(result.exitReason == .userExit(KeyPress(.character("c"), modifiers: .ctrl)))

    let uniqueSurfaces = host.distinctSurfaces
    #expect(
      uniqueSurfaces.count >= capture.surfaceCountAtFirstPhysicsFrame + 2,
      "expected selecting overflowed Logo Breaker to start gravity-driven frames"
    )
  }

  // A live Logo task can stop producing distinct pixels when the ball settles.
  // Wait for the menu itself, not a fixed number of later physics frames.
  // Framework AnimatedOverflowRuntimeTests uses a deterministic ticking tab to
  // prove post-open task and frame continuity independently of game motion.
  @Test(
    "overflow menu opens over an already animated gallery tab",
    .enabled(if: galleryRuntimeTestsEnabled, galleryRuntimeTestGateComment))
  func expandedOverflowMenuStaysVisibleAcrossAnimatedGalleryFrames() async throws {
    let terminalSize = CellSize(width: 80, height: 24)
    let rootIdentity = Identity(components: [.named("GalleryAnimatedOverflowMenuContinuity")])
    let view = GallerySelectionSeedHarness(initialSelection: .logo)
    let overflowTriggerCenter = try Self.centerOfText(
      "▼",
      in: view,
      terminalSize: terminalSize,
      rootIdentity: Identity(components: [
        .named("GalleryAnimatedOverflowMenuContinuity.BoundsProbe")
      ])
    )
    let host = GalleryTabSwitchRecordingHost(size: terminalSize)
    var surfaceCountAtTrigger = 0

    let result = try await Self.runHarness(
      host: host,
      terminalInputReader: GalleryTabSwitchAwaitedInputReader(
        frameSignal: host.frameSignal,
        stageClock: host.stageClock,
        steps: [
          .awaitCondition {
            let surfaces = host.distinctSurfaces
            guard surfaces.count >= 4, let surface = surfaces.last else {
              return false
            }
            return Self.containsBrailleDrawing(surface)
          },
          .eventFrom {
            surfaceCountAtTrigger = host.distinctSurfaces.count
            return .mouse(.init(kind: .down(.primary), location: overflowTriggerCenter))
          },
          .event(.mouse(.init(kind: .up(.primary), location: overflowTriggerCenter))),
          .awaitCondition {
            guard let surface = host.distinctSurfaces.last else { return false }
            return Self.showsExpandedOverflowMenu(surface)
          },
          .event(.key(KeyPress(.character("c"), modifiers: .ctrl))),
        ]),
      terminalSize: terminalSize,
      rootIdentity: rootIdentity,
      renderMode: .async,
      viewBuilder: { view }
    )

    #expect(result.exitReason == .userExit(KeyPress(.character("c"), modifiers: .ctrl)))

    // Continuity is measured from the first frame that actually shows the
    // open menu: the click-processing frames before it renders (the animated
    // ball keeps presenting distinct surfaces meanwhile) are legitimately
    // menu-less and must not count as missing.
    let surfacesAfterTrigger = Array(host.distinctSurfaces.dropFirst(surfaceCountAtTrigger))
    let firstOpenIndex = try #require(
      surfacesAfterTrigger.firstIndex(where: Self.showsExpandedOverflowMenu(_:)),
      """
      the overflow menu never opened after clicking its trigger; frames after \
      the click:
      \(surfacesAfterTrigger.prefix(3).map { $0.lines.joined(separator: "\n") }.joined(separator: "\n----\n"))
      """
    )
    let missingMenuSurfaces = surfacesAfterTrigger[firstOpenIndex...].filter {
      !Self.showsExpandedOverflowMenu($0)
    }

    #expect(
      missingMenuSurfaces.isEmpty,
      """
      Expected every frame after opening the overflow menu on an animated tab \
      to keep the expanded tab-items box visible. Missing frames: \
      \(missingMenuSurfaces.map { $0.lines.joined(separator: "\n") })
      """
    )
  }

  /// Whether `surface` shows the expanded overflow menu: the trigger's open
  /// glyph plus the overflowed tab item it lists.
  private static func showsExpandedOverflowMenu(_ surface: RasterSurface) -> Bool {
    let text = surface.lines.joined(separator: "\n")
    return text.contains("▲") && text.contains("Logo Breaker")
  }

  // Press inside the live, already-moving ball. Observe its grabbed color and
  // held movement before release, then wait for motion on both axes. This
  // prevents an untouched physics animation from masquerading as a drag pass.
  @Test(
    "gallery logo breaker tab keeps advancing after a drag release",
    .enabled(if: galleryRuntimeTestsEnabled, galleryRuntimeTestGateComment))
  func physicsTabKeepsAdvancingAfterDragRelease() async throws {
    let terminalSize = CellSize(width: 80, height: 24)
    let rootIdentity = Identity(components: [.named("GalleryPhysicsReleaseContinuity")])
    let view = GallerySelectionSeedHarness(initialSelection: .logo)
    let host = GalleryTabSwitchRecordingHost(size: terminalSize)
    let capture = GalleryPhysicsReleaseCapture()

    let result = try await Self.runHarness(
      host: host,
      terminalInputReader: GalleryTabSwitchAwaitedInputReader(
        frameSignal: host.frameSignal,
        stageClock: host.stageClock,
        steps: [
          .awaitCondition {
            host.distinctSurfaces.count >= 4
              && host.distinctSurfaces.last.flatMap(Self.brailleBounds(in:)) != nil
          },
          .eventFrom {
            // Aim at delivery time, not at the awaited frame: the gesture's
            // hit area is only the ball's own rect (`.contentShape(ballRect)`
            // in `LogoTab`), and the flying ball can leave a stale rect
            // between the last presented frame and this press — a miss grabs
            // nothing and the probe would just watch the autonomous ball.
            if let bounds = host.distinctSurfaces.last.flatMap(Self.brailleBounds(in:)) {
              capture.dragStart = Self.centerPoint(of: bounds)
            }
            capture.surfaceCountAtPress = host.distinctSurfaces.count
            capture.dragEnd = Point(x: capture.dragStart.x + 12, y: capture.dragStart.y - 5)
            return .mouse(.init(kind: .down(.primary), location: capture.dragStart))
          },
          .awaitCondition {
            let grabbed = host.distinctSurfaces.last.map(Self.containsGrabbedBall) ?? false
            capture.observedGrab = grabbed
            return grabbed
          },
          .eventFrom(
            delayNanoseconds: 30_000_000
          ) {
            .mouse(.init(kind: .dragged(.primary), location: capture.dragEnd))
          },
          .awaitCondition {
            guard let surface = host.distinctSurfaces.last,
              Self.containsGrabbedBall(surface),
              let bounds = Self.brailleBounds(in: surface)
            else { return false }
            capture.observedDrag =
              Self.centerPoint(of: bounds).containingCell != capture.dragStart.containingCell
            return capture.observedDrag
          },
          // The release follows the drag with no delay, mirroring the real
          // terminal arm: `DragGestureRecognizer.computeVelocity` reads a
          // trailing ~100ms window, and a paused release sharing the drag's
          // location would fall back to the stationary sample and report a
          // dead drop instead of a launch.
          .eventFrom {
            .mouse(.init(kind: .up(.primary), location: capture.dragEnd))
          },
          .awaitCondition {
            capture.surfaceCountAtRelease = host.distinctSurfaces.count
            return true
          },
          .awaitCondition {
            let centers = host.distinctSurfaces.dropFirst(capture.surfaceCountAtRelease)
              .compactMap { Self.brailleBounds(in: $0).map(Self.centerPoint(of:)) }
            return centers.count >= 3
              && Set(centers.map { $0.containingCell.x }).count >= 2
              && Set(centers.map { $0.containingCell.y }).count >= 2
          },
          .event(.key(KeyPress(.character("c"), modifiers: .ctrl))),
        ]),
      terminalSize: terminalSize,
      rootIdentity: rootIdentity,
      viewBuilder: { view }
    )

    #expect(result.exitReason == .userExit(KeyPress(.character("c"), modifiers: .ctrl)))
    #expect(
      capture.surfaceCountAtRelease >= 4,
      "expected gravity-driven frames before dragging the gallery Logo Breaker tab"
    )

    #expect(capture.observedGrab, "the live ball must visibly enter its grabbed state")
    #expect(capture.observedDrag, "the held ball must follow the delivered drag")
    let prePressCenters = host.distinctSurfaces.prefix(capture.surfaceCountAtPress)
      .compactMap { Self.brailleBounds(in: $0).map(Self.centerPoint(of:)) }
    #expect(
      Set(prePressCenters.map(\.containingCell)).count > 1,
      "the grab must target an already moving ball")
    let uniqueSurfaces = host.distinctSurfaces
    #expect(
      uniqueSurfaces.count >= capture.surfaceCountAtRelease + 3,
      "expected multiple physics-driven frames after release, not only drag/release frames"
    )
    let postReleaseCenters =
      uniqueSurfaces
      .dropFirst(max(0, capture.surfaceCountAtRelease - 1))
      .compactMap { Self.brailleBounds(in: $0).map(Self.centerPoint(of:)) }
    let xPositions = Set(postReleaseCenters.map { $0.containingCell.x })
    let yPositions = Set(postReleaseCenters.map { $0.containingCell.y })

    #expect(
      xPositions.count >= 2,
      "expected the released Logo Breaker ball to keep horizontal momentum; centers: \(postReleaseCenters)"
    )
    #expect(
      yPositions.count >= 2,
      "expected the released Logo Breaker ball to keep responding to gravity; centers: \(postReleaseCenters)"
    )
  }

  @Test(
    "real terminal host keeps gallery physics moving after drag release",
    .enabled(if: galleryRuntimeTestsEnabled, galleryRuntimeTestGateComment))
  func realTerminalHostPhysicsDragReleaseKeepsMoving() async throws {
    try await Self.realTerminalHostPhysicsDragReleaseKeepsMoving(
      mouseInputResolution: .preResolved(.cell),
      inputEncoding: .cells
    )
  }

  @Test(
    "real terminal pixel mouse input keeps gallery physics moving after drag release",
    .enabled(if: galleryRuntimeTestsEnabled, galleryRuntimeTestGateComment))
  func realTerminalPixelMousePhysicsDragReleaseKeepsMoving() async throws {
    try await Self.realTerminalHostPhysicsDragReleaseKeepsMoving(
      mouseInputResolution: .preResolved(
        .sgrPixels(metrics: .init(width: 9, height: 18, source: .reported))
      ),
      inputEncoding: .pixels(width: 9, height: 18)
    )
  }

  @Test(
    "scene-hosted real terminal keeps gallery physics moving",
    .enabled(if: galleryRuntimeTestsEnabled, galleryRuntimeTestGateComment))
  func sceneHostedRealTerminalPhysicsKeepsMoving() async throws {
    let terminalSize = CellSize(width: 80, height: 24)
    let pty = try #require(Self.makePseudoTerminal(size: terminalSize))
    defer {
      _ = close(pty.master)
      _ = close(pty.slave)
    }

    let host = POSIXTerminalHost(
      inputFileDescriptor: pty.slave,
      outputFileDescriptor: pty.slave,
      fallbackSize: terminalSize,
      capabilityProfile: .ansi16,
      mouseInputResolution: .preResolved(.cell)
    )
    let inputReader = InputReader(fileDescriptor: pty.slave)
    let runTask = Task {
      try await Self.runSceneHarness(
        scene: WindowGroup("Gallery Window") {
          GallerySelectionSeedHarness(initialSelection: .logo)
        }.keyCommands(GalleryView.keyCommands),
        host: host,
        terminalInputReader: inputReader,
        sessionName: "GalleryTabSwitchTests.SceneHostedPhysics"
      )
    }

    var screen = PTYVisibleScreen(size: terminalSize)
    let bounds = try await Self.collectDistinctBrailleBounds(
      on: pty.master,
      screen: &screen,
      minimumCount: 4
    )
    _ = close(pty.master)
    _ = try await runTask.value

    let centers = bounds.map(Self.centerPoint(of:))
    let yPositions = Set(centers.map { $0.containingCell.y })
    #expect(
      yPositions.count >= 2,
      "expected scene-hosted Logo Breaker to advance under gravity; centers: \(centers)"
    )
  }

  private static func realTerminalHostPhysicsDragReleaseKeepsMoving(
    mouseInputResolution: TerminalMouseInputResolution,
    inputEncoding: SGRMouseInputEncoding
  ) async throws {
    let terminalSize = CellSize(width: 80, height: 24)
    let rootIdentity = Identity(components: [.named("GalleryPhysicsRealTerminalRelease")])
    let pty = try #require(Self.makePseudoTerminal(size: terminalSize))
    defer {
      _ = close(pty.master)
      _ = close(pty.slave)
    }

    let host = POSIXTerminalHost(
      inputFileDescriptor: pty.slave,
      outputFileDescriptor: pty.slave,
      fallbackSize: terminalSize,
      capabilityProfile: .ansi16,
      mouseInputResolution: mouseInputResolution
    )
    let inputReader = InputReader(fileDescriptor: pty.slave)
    let runTask = Task {
      try await Self.runHarness(
        host: host,
        terminalInputReader: inputReader,
        terminalSize: terminalSize,
        rootIdentity: rootIdentity,
        viewBuilder: { GallerySelectionSeedHarness(initialSelection: .logo) }
      )
    }

    var screen = PTYVisibleScreen(size: terminalSize)
    let preDragBounds = try await Self.collectDistinctBrailleBounds(
      on: pty.master,
      screen: &screen,
      minimumCount: 4
    )
    let start = Self.centerPoint(of: try #require(preDragBounds.last))
    let end = Point(x: start.x + 12, y: start.y - 5)

    // The press must land in an earlier read cycle than the drag/release, so
    // the velocity tracker sees a non-zero interval between its first and
    // last samples: wait for the runtime to present a frame in response to
    // the press before continuing.
    try Self.writeAllBytes(Self.sgrPrimaryDown(at: start, encoding: inputEncoding), to: pty.master)
    try await Self.waitForNextFrame(on: pty.master, screen: &screen)

    // The drag and release are written back to back with no suspension point
    // between them. `DragGestureRecognizer.computeVelocity` derives release
    // velocity from samples inside a trailing ~100ms window; the drag and the
    // release share a location, so if a slow read cycle let more than 100ms
    // elapse between parsing them the tracker would fall back to the
    // stationary drag sample and report zero horizontal momentum. Keeping
    // them in the same parser pass bounds that interval to the read loop,
    // well under the window, with no wall-clock dependency.
    try Self.writeAllBytes(Self.sgrPrimaryDrag(at: end, encoding: inputEncoding), to: pty.master)
    try Self.writeAllBytes(Self.sgrPrimaryUp(at: end, encoding: inputEncoding), to: pty.master)

    let postReleaseBounds = try await Self.collectDistinctBrailleBounds(
      on: pty.master,
      screen: &screen,
      minimumCount: 4
    )
    _ = close(pty.master)
    _ = try await runTask.value

    let centers = postReleaseBounds.map(Self.centerPoint(of:))
    let xPositions = Set(centers.map { $0.containingCell.x })
    let yPositions = Set(centers.map { $0.containingCell.y })

    #expect(
      xPositions.count >= 2,
      "expected real-terminal drag release to preserve horizontal momentum; centers: \(centers)"
    )
    #expect(
      yPositions.count >= 2,
      "expected real-terminal drag release to resume gravity; centers: \(centers)"
    )
  }

  @Test(
    "gallery command palette lists tab commands",
    .enabled(if: galleryRuntimeTestsEnabled, galleryRuntimeTestGateComment))
  func galleryCommandPaletteListsTabCommands() async throws {
    let terminalSize = CellSize(width: 80, height: 24)
    let host = GalleryTabSwitchRecordingHost(size: terminalSize)
    let capture = GalleryCommandPaletteCapture()

    let reader = GalleryTabSwitchAwaitedInputReader(
      frameSignal: host.frameSignal,
      stageClock: host.stageClock,
      steps: [
        .awaitCondition {
          host.lastPresentedSurface != nil
        },
        .event(.key(KeyPress(.character("k"), modifiers: .ctrl))),
        .awaitCondition {
          guard let surface = host.lastPresentedSurface else {
            return false
          }
          let text = surface.lines.joined(separator: "\n")
          guard text.contains("Presentation Lab") else {
            return false
          }
          capture.paletteSurface = surface
          return true
        },
        .event(.key(KeyPress(.character("c"), modifiers: .ctrl))),
      ])
    let result = try await Self.runSceneHarness(
      scene: WindowGroup { GalleryView() }.keyCommands(GalleryView.keyCommands),
      host: host, terminalInputReader: reader,
      sessionName: "GalleryTabSwitchTests.SceneCommandPalette"
    )
    try await reader.requireNoWaitFailure()

    let paletteSurface = try #require(capture.paletteSurface)
    let paletteText = paletteSurface.lines.joined(separator: "\n")
    #expect(result.exitReason == .userExit(KeyPress(.character("c"), modifiers: .ctrl)))
    #expect(
      !paletteText.contains("No commands in the current scope."),
      "expected gallery palette commands; surface was:\n\(paletteText)"
    )
    #expect(
      paletteText.contains("Forms & Containers"),
      "expected the gallery palette to include tab commands; surface was:\n\(paletteText)"
    )
    #expect(
      paletteText.contains("Presentation Lab"),
      "expected the gallery palette to include descriptor-backed tab commands; surface was:\n\(paletteText)"
    )
  }

  @Test("gallery command palette omits the redundant cancel button")
  func galleryCommandPaletteOmitsRedundantCancelButton() throws {
    let terminalSize = CellSize(width: 80, height: 40)
    let rootIdentity = Identity(components: [.named("GalleryCommandPaletteNoCancelButton")])
    let host = GalleryTabSwitchRecordingHost(size: terminalSize)
    var environment = EnvironmentValues()
    environment.terminalSize = terminalSize
    environment.terminalAppearance = host.appearance
    let scheduler = FrameScheduler()
    let focusTracker = FocusTracker(invalidationIdentities: [rootIdentity])
    let runLoop = RunLoop(
      rootIdentity: rootIdentity,
      host: host,
      terminalInputReader: GalleryTabSwitchScriptedInput(events: []),
      signalReader: GalleryTabSwitchEmptySignals(),
      scheduler: scheduler,
      sceneStateStore: SceneStateStore(
        initialState: 0,
        invalidationIdentities: [rootIdentity]
      ),
      focusTracker: focusTracker,
      environmentValues: environment,
      proposal: .init(width: terminalSize.width, height: terminalSize.height),
      viewBuilder: { _, _ in GalleryView() }
    )
    runLoop.installKeyCommands(GalleryView.keyCommands)
    focusTracker.invalidator = scheduler

    func render() throws -> String {
      var rendered = 0
      try runLoop.renderPendingFramesSync(acquiredFrames: &rendered)
      return try #require(host.lastPresentedSurface).lines.joined(separator: "\n")
    }

    scheduler.requestInvalidation(of: [rootIdentity])
    _ = try render()
    for _ in 0..<3 {
      scheduler.requestInvalidation(of: [rootIdentity])
      _ = try render()
    }

    #expect(
      runLoop.handle(.input(.key(.character("k"), modifiers: .ctrl))) == nil
    )
    let paletteText = try render()
    #expect(paletteText.contains("Presentation Lab"))
    let focusRegionIdentities = runLoop.routingSemanticSnapshot.focusRegions.map(\.identity)
    #expect(
      focusRegionIdentities.count == 2,
      "expected the palette to remove the redundant footer focus target; regions: \(focusRegionIdentities)"
    )
    #expect(
      !paletteText.contains("Cancel"),
      "expected the gallery palette not to render a redundant cancel button; surface was:\n\(paletteText)"
    )
  }

  @Test("gallery command palette focuses its filter after opening from shortcut")
  func galleryCommandPaletteFocusesFilterAfterShortcutOpen() throws {
    let terminalSize = CellSize(width: 80, height: 24)
    let rootIdentity = Identity(components: [.named("GalleryCommandPaletteFilterFocus")])
    let host = GalleryTabSwitchRecordingHost(size: terminalSize)
    var environment = EnvironmentValues()
    environment.terminalSize = terminalSize
    environment.terminalAppearance = host.appearance
    let scheduler = FrameScheduler()
    let focusTracker = FocusTracker(invalidationIdentities: [rootIdentity])
    let runLoop = RunLoop(
      rootIdentity: rootIdentity,
      host: host,
      terminalInputReader: GalleryTabSwitchScriptedInput(events: []),
      signalReader: GalleryTabSwitchEmptySignals(),
      scheduler: scheduler,
      sceneStateStore: SceneStateStore(
        initialState: 0,
        invalidationIdentities: [rootIdentity]
      ),
      focusTracker: focusTracker,
      environmentValues: environment,
      proposal: .init(width: terminalSize.width, height: terminalSize.height),
      viewBuilder: { _, _ in GalleryView() }
    )
    runLoop.installKeyCommands(GalleryView.keyCommands)
    focusTracker.invalidator = scheduler

    scheduler.requestInvalidation(of: [rootIdentity])
    var rendered = 0
    try runLoop.renderPendingFramesSync(acquiredFrames: &rendered)

    for _ in 0..<3 {
      scheduler.requestInvalidation(of: [rootIdentity])
      var settleFrames = 0
      try runLoop.renderPendingFramesSync(acquiredFrames: &settleFrames)
    }

    let openReason = runLoop.handle(
      .input(.key(.character("k"), modifiers: .ctrl))
    )
    #expect(openReason == nil)

    rendered = 0
    try runLoop.renderPendingFramesSync(acquiredFrames: &rendered)
    let openPaletteText = try #require(host.lastPresentedSurface).lines.joined(separator: "\n")
    #expect(openPaletteText.contains("Presentation Lab"))

    let typeReason = runLoop.handle(
      .input(.key(.character("z"), modifiers: []))
    )
    #expect(typeReason == nil)

    rendered = 0
    try runLoop.renderPendingFramesSync(acquiredFrames: &rendered)
    let paletteText = try #require(host.lastPresentedSurface).lines.joined(separator: "\n")
    #expect(
      paletteText.contains("No matches."),
      "expected typing immediately after ⌃K to edit the filter; surface was:\n\(paletteText)"
    )
  }

  @Test("gallery command palette uses local selection for keyboard navigation")
  func galleryCommandPaletteUsesLocalSelectionForKeyboardNavigation() throws {
    let terminalSize = CellSize(width: 80, height: 24)
    let rootIdentity = Identity(components: [.named("GalleryCommandPaletteKeyboardSelection")])
    let host = GalleryTabSwitchRecordingHost(size: terminalSize)
    var environment = EnvironmentValues()
    environment.terminalSize = terminalSize
    environment.terminalAppearance = host.appearance
    let scheduler = FrameScheduler()
    let focusTracker = FocusTracker(invalidationIdentities: [rootIdentity])
    let runLoop = RunLoop(
      rootIdentity: rootIdentity,
      host: host,
      terminalInputReader: GalleryTabSwitchScriptedInput(events: []),
      signalReader: GalleryTabSwitchEmptySignals(),
      scheduler: scheduler,
      sceneStateStore: SceneStateStore(
        initialState: 0,
        invalidationIdentities: [rootIdentity]
      ),
      focusTracker: focusTracker,
      environmentValues: environment,
      proposal: .init(width: terminalSize.width, height: terminalSize.height),
      viewBuilder: { _, _ in GalleryView() }
    )
    runLoop.installKeyCommands(GalleryView.keyCommands)
    focusTracker.invalidator = scheduler

    func render() throws -> String {
      var rendered = 0
      try runLoop.renderPendingFramesSync(acquiredFrames: &rendered)
      return try #require(host.lastPresentedSurface).lines.joined(separator: "\n")
    }

    scheduler.requestInvalidation(of: [rootIdentity])
    _ = try render()
    for _ in 0..<3 {
      scheduler.requestInvalidation(of: [rootIdentity])
      _ = try render()
    }

    #expect(
      runLoop.handle(.input(.key(.character("k"), modifiers: .ctrl))) == nil
    )
    var paletteText = try render()
    #expect(
      paletteText.contains("> Logo"),
      "expected top command to be selected after opening; surface was:\n\(paletteText)"
    )
    let filterFocusIdentity = try #require(focusTracker.currentFocusIdentity)

    #expect(runLoop.handle(.input(.key(.arrowDown))) == nil)
    paletteText = try render()
    #expect(
      paletteText.contains("> Counter"),
      "expected Down to move the local selection to the next command; surface was:\n\(paletteText)"
    )
    #expect(focusTracker.currentFocusIdentity == filterFocusIdentity)

    #expect(runLoop.handle(.input(.key(.tab))) == nil)
    paletteText = try render()
    #expect(
      paletteText.contains("> Styles"),
      "expected Tab to move the local selection like Down; surface was:\n\(paletteText)"
    )
    #expect(focusTracker.currentFocusIdentity == filterFocusIdentity)

    #expect(runLoop.handle(.input(.key(.tab, modifiers: .shift))) == nil)
    paletteText = try render()
    #expect(
      paletteText.contains("> Counter"),
      "expected Back-Tab to move the local selection like Up; surface was:\n\(paletteText)"
    )
    #expect(focusTracker.currentFocusIdentity == filterFocusIdentity)

    #expect(runLoop.handle(.input(.key(.character("o")))) == nil)
    paletteText = try render()
    #expect(
      paletteText.contains("> Counter"),
      "expected typing to keep the valid selected command while filtering; surface was:\n\(paletteText)"
    )
    #expect(focusTracker.currentFocusIdentity == filterFocusIdentity)

    #expect(runLoop.handle(.input(.key(.backspace))) == nil)
    paletteText = try render()
    #expect(
      paletteText.contains("> Counter"),
      "expected deleting the query to keep the still-valid selected command; surface was:\n\(paletteText)"
    )
    #expect(focusTracker.currentFocusIdentity == filterFocusIdentity)

    for _ in 0..<(GalleryView.tabDescriptors.count - 2) {
      #expect(runLoop.handle(.input(.key(.arrowDown))) == nil)
      _ = try render()
    }
    paletteText = try render()
    #expect(
      paletteText.contains("> \(GalleryView.tabDescriptors.last?.title ?? "")"),
      "expected the selected row to stay visible as keyboard navigation moves beyond the first page; surface was:\n\(paletteText)"
    )
    #expect(focusTracker.currentFocusIdentity == filterFocusIdentity)

    for character in "calc" {
      #expect(runLoop.handle(.input(.key(.character(character)))) == nil)
      _ = try render()
    }
    paletteText = try render()
    #expect(
      paletteText.contains("> Calculator"),
      "expected filtering away the selected command to reset to the first match; surface was:\n\(paletteText)"
    )
    #expect(focusTracker.currentFocusIdentity == filterFocusIdentity)

    #expect(runLoop.handle(.input(.key(.return))) == nil)
    let openedText = try render()
    #expect(!openedText.contains("Presentation Lab"))
    #expect(
      openedText.contains("AC"),
      "expected Return to open the selected Calculator command; surface was:\n\(openedText)"
    )
  }

  @Test("gallery command palette rows stay clickable")
  func galleryCommandPaletteRowsStayClickable() throws {
    let terminalSize = CellSize(width: 80, height: 24)
    let rootIdentity = Identity(components: [.named("GalleryCommandPaletteClickRows")])
    let host = GalleryTabSwitchRecordingHost(size: terminalSize)
    var environment = EnvironmentValues()
    environment.terminalSize = terminalSize
    environment.terminalAppearance = host.appearance
    let scheduler = FrameScheduler()
    let focusTracker = FocusTracker(invalidationIdentities: [rootIdentity])
    let runLoop = RunLoop(
      rootIdentity: rootIdentity,
      host: host,
      terminalInputReader: GalleryTabSwitchScriptedInput(events: []),
      signalReader: GalleryTabSwitchEmptySignals(),
      scheduler: scheduler,
      sceneStateStore: SceneStateStore(
        initialState: 0,
        invalidationIdentities: [rootIdentity]
      ),
      focusTracker: focusTracker,
      environmentValues: environment,
      proposal: .init(width: terminalSize.width, height: terminalSize.height),
      viewBuilder: { _, _ in GalleryView() }
    )
    runLoop.installKeyCommands(GalleryView.keyCommands)
    focusTracker.invalidator = scheduler

    func render() throws -> String {
      var rendered = 0
      try runLoop.renderPendingFramesSync(acquiredFrames: &rendered)
      return try #require(host.lastPresentedSurface).lines.joined(separator: "\n")
    }

    scheduler.requestInvalidation(of: [rootIdentity])
    _ = try render()
    for _ in 0..<3 {
      scheduler.requestInvalidation(of: [rootIdentity])
      _ = try render()
    }

    #expect(
      runLoop.handle(.input(.key(.character("k"), modifiers: .ctrl))) == nil
    )
    _ = try render()
    let paletteSurface = try #require(host.lastPresentedSurface)
    let click = try #require(
      Self.centerOfText("Life", in: paletteSurface)
    )

    #expect(
      runLoop.handle(
        .input(.mouse(.init(kind: .down(.primary), location: click)))
      ) == nil
    )
    #expect(
      runLoop.handle(
        .input(.mouse(.init(kind: .up(.primary), location: click)))
      ) == nil
    )

    let openedText = try render()
    #expect(!openedText.contains("Presentation Lab"))
    #expect(
      openedText.contains("Conway's Life"),
      "expected clicking a palette row to open that command; surface was:\n\(openedText)"
    )
  }

  @Test(
    "presentation lab sheet and confirmation actions stay clickable",
    .enabled(if: galleryRuntimeTestsEnabled, galleryRuntimeTestGateComment))
  func presentationLabSheetAndConfirmationActionsStayClickable() async throws {
    // Tall enough for the whole lab: the "Last event" readout this test waits
    // on is row 27, and an interactive frame is clipped to its host.
    let terminalSize = CellSize(width: 80, height: 32)
    let rootIdentity = Identity(components: [.named("GalleryPresentationLabActionClick")])
    let sheetClickCenter = try Self.centerOfText(
      "Sheet",
      in: PresentationLabTab(),
      terminalSize: terminalSize,
      rootIdentity: Identity(components: [
        .named("GalleryPresentationLabActionClick.SheetProbe")
      ])
    )
    let confirmClickCenter = try Self.centerOfText(
      "Confirm",
      in: PresentationLabTab(),
      terminalSize: terminalSize,
      rootIdentity: Identity(components: [
        .named("GalleryPresentationLabActionClick.ConfirmProbe")
      ])
    )
    let host = GalleryTabSwitchRecordingHost(size: terminalSize)
    let capture = GalleryPresentationLabCapture()

    let result = try await Self.runHarness(
      host: host,
      terminalInputReader: GalleryTabSwitchAwaitedInputReader(
        frameSignal: host.frameSignal,
        stageClock: host.stageClock,
        steps: [
          .awaitCondition {
            host.lastPresentedSurface?.lines.joined(separator: "\n")
              .contains("Presentation Lab") == true
          },
          .event(.mouse(.init(kind: .down(.primary), location: sheetClickCenter))),
          .event(.mouse(.init(kind: .up(.primary), location: sheetClickCenter))),
          .awaitCondition {
            guard let surface = host.lastPresentedSurface else {
              return false
            }
            let text = surface.lines.joined(separator: "\n")
            guard text.contains("Sheet content"),
              let closeCenter = Self.centerOfText("Close", in: surface)
            else {
              return false
            }
            capture.sheetCloseCenter = closeCenter
            return true
          },
          .eventFrom {
            .mouse(.init(kind: .down(.primary), location: capture.sheetCloseCenter))
          },
          .eventFrom {
            .mouse(.init(kind: .up(.primary), location: capture.sheetCloseCenter))
          },
          .awaitCondition {
            guard let text = host.lastPresentedSurface?.lines.joined(separator: "\n") else {
              return false
            }
            return !text.contains("Sheet content") && text.contains("Sheet closed")
          },
          .event(.mouse(.init(kind: .down(.primary), location: confirmClickCenter))),
          .event(.mouse(.init(kind: .up(.primary), location: confirmClickCenter))),
          .awaitCondition {
            guard let surface = host.lastPresentedSurface else {
              return false
            }
            let text = surface.lines.joined(separator: "\n")
            guard text.contains("Reset presentation state?"),
              let resetCenter = Self.centerOfText(
                "Reset",
                in: surface,
                chooseLast: true
              )
            else {
              return false
            }
            capture.confirmResetCenter = resetCenter
            return true
          },
          .eventFrom {
            .mouse(.init(kind: .down(.primary), location: capture.confirmResetCenter))
          },
          .eventFrom {
            .mouse(.init(kind: .up(.primary), location: capture.confirmResetCenter))
          },
          .awaitCondition {
            guard let text = host.lastPresentedSurface?.lines.joined(separator: "\n") else {
              return false
            }
            return !text.contains("Reset presentation state?")
              && text.contains("Confirmation reset")
          },
          .event(.key(KeyPress(.character("c"), modifiers: .ctrl))),
        ]),
      terminalSize: terminalSize,
      rootIdentity: rootIdentity,
      viewBuilder: { PresentationLabTab() }
    )

    #expect(result.exitReason == .userExit(KeyPress(.character("c"), modifiers: .ctrl)))
    let finalText = try #require(host.lastPresentedSurface).lines.joined(separator: "\n")
    #expect(!finalText.contains("Sheet content"))
    #expect(!finalText.contains("Reset presentation state?"))
    #expect(finalText.contains("Confirmation reset"))
  }

  @Test(
    "default async palette open and dismiss publish valid shared raster damage",
    .enabled(if: galleryRuntimeTestsEnabled, galleryRuntimeTestGateComment))
  func defaultAsyncPaletteOpenAndDismissPublishValidSharedRasterDamage() async throws {
    let terminalSize = CellSize(width: 80, height: 24)
    let rootIdentity = Identity(components: [.named("GalleryPaletteDamageContract")])
    let view = GallerySelectionSeedHarness(initialSelection: .counter)
    let host = GalleryDamageValidatingHost(size: terminalSize)

    let result = try await Self.runHarness(
      host: host,
      terminalInputReader: GalleryTabSwitchAwaitedInputReader(
        frameSignal: host.frameSignal,
        stageClock: host.stageClock,
        steps: [
          .awaitCondition {
            host.lastPresentedSurface?.lines.joined(separator: "\n").contains("Counter") == true
          },
          .event(.key(KeyPress(.character("k"), modifiers: .ctrl))),
          .awaitCondition {
            guard let text = host.lastPresentedSurface?.lines.joined(separator: "\n") else {
              return false
            }
            return containsSeedHarnessPaletteSurface(text)
          },
          .event(.key(KeyPress(.escape, modifiers: []))),
          .awaitCondition {
            guard let text = host.lastPresentedSurface?.lines.joined(separator: "\n") else {
              return false
            }
            return !containsSeedHarnessPaletteSurface(text)
          },
          .event(.key(KeyPress(.character("c"), modifiers: .ctrl))),
        ]),
      terminalSize: terminalSize,
      rootIdentity: rootIdentity,
      renderMode: .async,
      viewBuilder: { view }
    )

    #expect(result.exitReason == .userExit(KeyPress(.character("c"), modifiers: .ctrl)))
    #expect(
      host.surfaces.contains {
        containsSeedHarnessPaletteSurface($0.lines.joined(separator: "\n"))
      },
      "expected at least one recorded surface to contain the command palette"
    )
    #expect(
      host.surfaces.last.map { containsSeedHarnessPaletteSurface($0.lines.joined(separator: "\n")) }
        == false,
      "expected the final surface to dismiss the command palette"
    )
    #expect(
      host.damages.contains { damage in
        guard let damage else {
          return true
        }
        return damage.textRows.count > 1
      },
      "expected at least one broad or nil damage frame during palette open/dismiss"
    )
  }

  @Test(
    "scene-hosted gallery stays on Todo after deleting the top todo row",
    .enabled(if: galleryRuntimeTestsEnabled, galleryRuntimeTestGateComment))
  func sceneHostedGalleryDeletingTopTodoRowKeepsTodoVisible() async throws {
    let terminalSize = CellSize(width: 80, height: 24)
    let todoClickCenter = try Self.centerOfText(
      "Todo",
      in: GalleryView(),
      terminalSize: terminalSize,
      rootIdentity: Identity(components: [
        .named("GalleryTodoDeleteSceneHostedBounds.TodoProbe")
      ])
    )
    let deleteClickCenter = try Self.centerOfText(
      "×",
      in: GallerySelectionSeedHarness(initialSelection: .todo),
      terminalSize: terminalSize,
      rootIdentity: Identity(components: [
        .named("GalleryTodoDeleteSceneHostedBounds.DeleteProbe")
      ]),
      chooseTopMost: true
    )

    let pty = try #require(Self.makePseudoTerminal(size: terminalSize))
    defer {
      _ = close(pty.master)
      _ = close(pty.slave)
    }

    let host = POSIXTerminalHost(
      inputFileDescriptor: pty.slave,
      outputFileDescriptor: pty.slave,
      fallbackSize: terminalSize,
      capabilityProfile: .previewUnicode
    )
    let inputReader = InputReader(fileDescriptor: pty.slave)

    let runTask = Task {
      try await Self.runSceneHarness(
        scene: WindowGroup("Gallery Window") {
          GalleryView()
        }.keyCommands(GalleryView.keyCommands),
        host: host,
        terminalInputReader: inputReader,
        sessionName: "GalleryTabSwitchTests.SceneHostedGalleryDelete"
      )
    }

    var screen = PTYVisibleScreen(size: terminalSize)

    let initialScreen = try await Self.waitForScreen(
      on: pty.master,
      screen: &screen
    ) { rendered in
      rendered.contains("Counter") && rendered.contains("Todo")
    }
    #expect(
      initialScreen.contains("Counter"),
      "expected the initial gallery frame to render; screen was:\n\(initialScreen)"
    )

    try Self.writeAllBytes(
      Self.sgrPrimaryClick(at: todoClickCenter),
      to: pty.master
    )

    let todoScreen = try await Self.waitForScreen(
      on: pty.master,
      screen: &screen
    ) { rendered in
      rendered.contains("remaining") && rendered.contains("Write docs")
    }
    #expect(
      todoScreen.contains("remaining"),
      "expected the Todo tab after clicking Todo; screen was:\n\(todoScreen)"
    )

    try Self.writeAllBytes(
      Self.sgrPrimaryClick(at: deleteClickCenter),
      to: pty.master
    )

    let afterDeleteScreen = try await Self.waitForScreen(
      on: pty.master,
      screen: &screen
    ) { rendered in
      rendered.contains("remaining") && !rendered.contains("Write docs")
    }

    let stableAfterDeleteScreen = try await Self.observeScreenWhileAbsent(
      on: pty.master,
      screen: &screen,
      timeoutNanoseconds: 400_000_000
    ) { rendered in
      rendered.contains("A SwiftUI-shaped terminal UI")
    }

    _ = close(pty.master)

    _ = try await runTask.value

    #expect(
      afterDeleteScreen.contains("remaining"),
      "expected the Todo tab to remain visible after deleting the top row; screen was:\n\(afterDeleteScreen)"
    )
    #expect(
      !afterDeleteScreen.contains("A SwiftUI-shaped terminal UI"),
      "expected not to snap back to the Counter tab; screen was:\n\(afterDeleteScreen)"
    )
    #expect(
      !stableAfterDeleteScreen.contains("A SwiftUI-shaped terminal UI"),
      "expected follow-up frames to stay on Todo after deleting the top row; screen was:\n\(stableAfterDeleteScreen)"
    )
    #expect(
      stableAfterDeleteScreen.contains("2 remaining"),
      "expected the deletion to persist across follow-up frames; screen was:\n\(stableAfterDeleteScreen)"
    )
  }

  private static func boundsOfText(
    _ target: String,
    in surface: RasterSurface
  ) -> CellRect? {
    for (row, line) in surface.lines.enumerated() {
      guard let range = line.range(of: target) else {
        continue
      }

      let column = line.distance(from: line.startIndex, to: range.lowerBound)
      return CellRect(
        origin: CellPoint(x: column, y: row),
        size: CellSize(width: target.count, height: 1)
      )
    }
    return nil
  }

  private static func centerOfText(
    _ target: String,
    in view: some View,
    terminalSize: CellSize,
    rootIdentity: Identity,
    chooseTopMost: Bool = false
  ) throws -> Point {
    var env = EnvironmentValues()
    env.terminalSize = terminalSize
    let artifacts = DefaultRenderer().render(
      AnyView(view),
      context: .init(identity: rootIdentity, environmentValues: env),
      proposal: .init(width: terminalSize.width, height: terminalSize.height)
    )
    let bounds = try #require(Self.boundsOfText(target, in: artifacts.rasterSurface))
    return Self.centerPoint(of: bounds)
  }

  private static func centerOfText(
    _ target: String,
    in surface: RasterSurface,
    chooseLast: Bool = false
  ) -> Point? {
    if chooseLast {
      for row in surface.lines.indices.reversed() {
        let line = surface.lines[row]
        guard let range = line.range(of: target, options: .backwards) else {
          continue
        }
        let column = line.distance(from: line.startIndex, to: range.lowerBound)
        return Point(CellPoint(x: column + target.count / 2, y: row))
      }
      return nil
    }

    for (row, line) in surface.lines.enumerated() {
      guard let range = line.range(of: target) else { continue }
      let column = line.distance(from: line.startIndex, to: range.lowerBound)
      return Point(CellPoint(x: column + target.count / 2, y: row))
    }
    return nil
  }

  private static func centerPoint(of rect: CellRect) -> Point {
    Point(
      CellPoint(
        x: rect.origin.x + rect.size.width / 2,
        y: rect.origin.y + rect.size.height / 2
      )
    )
  }

  private static func containsGrabbedBall(_ surface: RasterSurface) -> Bool {
    surface.cells.joined().contains { cell in
      cell.style?.foregroundColor == .white
        && cell.character.unicodeScalars.contains { (0x2801...0x28FF).contains(Int($0.value)) }
    }
  }

  private static func containsBrailleDrawing(_ surface: RasterSurface) -> Bool {
    surface.lines.contains { line in
      line.unicodeScalars.contains { scalar in
        (0x2800...0x28FF).contains(Int(scalar.value))
      }
    }
  }

  private static func brailleBounds(in surface: RasterSurface) -> CellRect? {
    var minX = Int.max
    var minY = Int.max
    var maxX = Int.min
    var maxY = Int.min

    for (y, line) in surface.lines.enumerated() {
      var x = 0
      for scalar in line.unicodeScalars {
        if (0x2800...0x28FF).contains(Int(scalar.value)) {
          minX = min(minX, x)
          minY = min(minY, y)
          maxX = max(maxX, x)
          maxY = max(maxY, y)
        }
        x += 1
      }
    }

    guard minX <= maxX, minY <= maxY else {
      return nil
    }
    return CellRect(
      origin: CellPoint(x: minX, y: minY),
      size: CellSize(width: maxX - minX + 1, height: maxY - minY + 1)
    )
  }

  private static func brailleBounds(in rendered: String) -> CellRect? {
    var minX = Int.max
    var minY = Int.max
    var maxX = Int.min
    var maxY = Int.min

    for (y, line) in rendered.split(separator: "\n", omittingEmptySubsequences: false)
      .enumerated()
    {
      var x = 0
      for scalar in line.unicodeScalars {
        if (0x2800...0x28FF).contains(Int(scalar.value)) {
          minX = min(minX, x)
          minY = min(minY, y)
          maxX = max(maxX, x)
          maxY = max(maxY, y)
        }
        x += 1
      }
    }

    guard minX <= maxX, minY <= maxY else {
      return nil
    }
    return CellRect(
      origin: CellPoint(x: minX, y: minY),
      size: CellSize(width: maxX - minX + 1, height: maxY - minY + 1)
    )
  }

  @MainActor
  private static func runHarness<V: View>(
    host: GalleryTabSwitchRecordingHost,
    terminalSize: CellSize,
    events: [InputEvent],
    rootIdentity: Identity,
    renderMode: RuntimeRenderMode = .sync,
    viewBuilder: @escaping () -> V
  ) async throws -> RunLoopResult<Int> {
    try await runHarness(
      host: host,
      terminalInputReader: GalleryTabSwitchScriptedInput(events: events),
      terminalSize: terminalSize,
      rootIdentity: rootIdentity,
      renderMode: renderMode,
      viewBuilder: viewBuilder
    )
  }

  @MainActor
  private static func runHarness<V: View>(
    host: any TerminalHost,
    terminalInputReader: GalleryTabSwitchAwaitedInputReader,
    terminalSize: CellSize,
    rootIdentity: Identity,
    renderMode: RuntimeRenderMode = .sync,
    viewBuilder: @escaping () -> V
  ) async throws -> RunLoopResult<Int> {
    let result = try await runHarness(
      host: host,
      terminalInputReader: terminalInputReader as any TerminalInputReading,
      terminalSize: terminalSize,
      rootIdentity: rootIdentity,
      renderMode: renderMode,
      viewBuilder: viewBuilder
    )
    try await terminalInputReader.requireNoWaitFailure()
    return result
  }

  @MainActor
  private static func runHarness<V: View>(
    host: any TerminalHost,
    terminalInputReader: any TerminalInputReading,
    terminalSize: CellSize,
    rootIdentity: Identity,
    renderMode: RuntimeRenderMode = .sync,
    viewBuilder: @escaping () -> V
  ) async throws -> RunLoopResult<Int> {
    var env = EnvironmentValues()
    env.terminalSize = terminalSize
    let runLoop = RunLoop(
      rootIdentity: rootIdentity,
      host: host,
      terminalInputReader: terminalInputReader,
      signalReader: GalleryTabSwitchEmptySignals(),
      scheduler: FrameScheduler(),
      sceneStateStore: SceneStateStore(
        initialState: 0,
        invalidationIdentities: [rootIdentity]
      ),
      focusTracker: FocusTracker(
        invalidationIdentities: [rootIdentity]
      ),
      environmentValues: env,
      proposal: .init(width: terminalSize.width, height: terminalSize.height),
      viewBuilder: { _, _ in viewBuilder() }
    )
    // These gallery tests exercise tab, gesture, and scene composition. The
    // async frame-tail contract is covered separately, so keep this harness on
    // the deterministic sync path under Linux load.
    runLoop.installKeyCommands(GalleryView.keyCommands)
    runLoop.renderMode = renderMode
    return try await runLoop.run()
  }

  @MainActor
  private static func runSceneHarness<S: Scene>(
    scene: S,
    host: any TerminalHost,
    terminalInputReader: any TerminalInputReading,
    sessionName: String
  ) async throws -> RunLoopResult<SceneSessionState> {
    let selections = collectWindowSceneSelections(from: scene)
    guard let selection = selections.first else {
      throw AppLaunchError.noScenes
    }
    guard selections.count == 1 else {
      fatalError("expected a single scene for the gallery test harness")
    }

    return try await selection.run(
      sessionName: sessionName,
      resources: .init(
        host: host,
        terminalInputReader: terminalInputReader,
        signalReader: GalleryTabSwitchEmptySignals(),
        scheduler: FrameScheduler(),
        renderMode: .sync
      ),
      sceneStateStore: SceneStateStore(
        initialState: SceneSessionState(),
        invalidationIdentities: [selection.rootIdentity]
      ),
      focusTracker: FocusTracker(
        invalidationIdentities: [selection.rootIdentity]
      )
    )
  }

  private static func makePseudoTerminal(
    size: CellSize
  ) -> (master: Int32, slave: Int32)? {
    var master: Int32 = -1
    var slave: Int32 = -1
    var windowSize = winsize(
      ws_row: UInt16(max(1, size.height)),
      ws_col: UInt16(max(1, size.width)),
      ws_xpixel: 0,
      ws_ypixel: 0
    )

    guard
      openpty(
        &master,
        &slave,
        nil,
        nil,
        &windowSize
      ) == 0
    else {
      return nil
    }

    let currentFlags = fcntl(master, F_GETFL)
    guard currentFlags >= 0 else {
      _ = close(master)
      _ = close(slave)
      return nil
    }
    guard fcntl(master, F_SETFL, currentFlags | O_NONBLOCK) == 0 else {
      _ = close(master)
      _ = close(slave)
      return nil
    }

    return (master, slave)
  }

  private static func writeAllBytes(
    _ bytes: [UInt8],
    to fileDescriptor: Int32
  ) throws {
    var totalBytesWritten = 0

    try bytes.withUnsafeBytes { rawBuffer in
      guard let baseAddress = rawBuffer.baseAddress else {
        return
      }

      while totalBytesWritten < bytes.count {
        let nextAddress = unsafe baseAddress.advanced(by: totalBytesWritten)
        let bytesRemaining = bytes.count - totalBytesWritten
        let bytesWritten = unsafe write(fileDescriptor, nextAddress, bytesRemaining)
        guard bytesWritten >= 0 else {
          throw TerminalHostError.failedToWrite(errno: errno)
        }
        totalBytesWritten += bytesWritten
      }
    }
  }

  private static func sgrPrimaryClick(
    at point: Point
  ) -> [UInt8] {
    sgrMouse(encodedButton: 0, terminator: "M", at: point)
      + sgrMouse(encodedButton: 0, terminator: "m", at: point)
  }

  private static func sgrPrimaryDown(
    at point: Point,
    encoding: SGRMouseInputEncoding = .cells
  ) -> [UInt8] {
    sgrMouse(encodedButton: 0, terminator: "M", at: point, encoding: encoding)
  }

  private static func sgrPrimaryDrag(
    at point: Point,
    encoding: SGRMouseInputEncoding = .cells
  ) -> [UInt8] {
    sgrMouse(encodedButton: 32, terminator: "M", at: point, encoding: encoding)
  }

  private static func sgrPrimaryUp(
    at point: Point,
    encoding: SGRMouseInputEncoding = .cells
  ) -> [UInt8] {
    sgrMouse(encodedButton: 0, terminator: "m", at: point, encoding: encoding)
  }

  private static func sgrMouse(
    encodedButton: Int,
    terminator: String,
    at point: Point,
    encoding: SGRMouseInputEncoding = .cells
  ) -> [UInt8] {
    let encoded = encoding.encodedCoordinates(for: point)
    return Array(
      "\u{001B}[<\(encodedButton);\(encoded.x);\(encoded.y)\(terminator)"
        .utf8
    )
  }

  private enum ScreenWaitError: Error, CustomStringConvertible {
    case timedOut(rendered: String)
    case forbiddenStateObserved(rendered: String)

    var description: String {
      switch self {
      case .timedOut(let rendered):
        "Timed out waiting for screen condition; last screen was:\n\(rendered)"
      case .forbiddenStateObserved(let rendered):
        "Observed forbidden screen state:\n\(rendered)"
      }
    }
  }

  private static func waitForScreen(
    on fileDescriptor: Int32,
    screen: inout PTYVisibleScreen,
    condition: (String) -> Bool
  ) async throws -> String {
    var rendered = screen.renderedText
    let initial = try readAvailableBytes(from: fileDescriptor)
    if !initial.bytes.isEmpty {
      screen.feed(initial.bytes)
      rendered = screen.renderedText
    }
    if condition(rendered) {
      return rendered
    }

    let readable = PTYReadableSource(fileDescriptor: fileDescriptor)
    var outcome: Result<String, any Error> = .failure(
      ScreenWaitError.timedOut(rendered: rendered)
    )
    for await _ in readable.events {
      let next: (bytes: [UInt8], reachedEOF: Bool)
      do {
        next = try readAvailableBytes(from: fileDescriptor)
      } catch {
        outcome = .failure(error)
        break
      }
      if !next.bytes.isEmpty {
        screen.feed(next.bytes)
        rendered = screen.renderedText
      }
      if condition(rendered) {
        outcome = .success(rendered)
        break
      }
      if next.reachedEOF {
        // The PTY closed before the screen reached the awaited state — the
        // condition can never hold now, so fail rather than await forever.
        outcome = .failure(ScreenWaitError.timedOut(rendered: rendered))
        break
      }
    }
    // Tear the read source fully down *before* returning, so the caller may
    // safely close the file descriptor.
    await readable.cancel()
    return try outcome.get()
  }

  private static func observeScreenWhileAbsent(
    on fileDescriptor: Int32,
    screen: inout PTYVisibleScreen,
    timeoutNanoseconds: UInt64,
    pollNanoseconds: UInt64 = 5_000_000,
    forbidden: (String) -> Bool
  ) async throws -> String {
    // A bounded *negative* assertion: confirm `forbidden` stays false for a
    // fixed observation window. There is no event that signals "nothing
    // happened", so this deliberately keeps a wall-clock loop — a documented
    // test-sync ratchet exception.
    let deadline = DispatchTime.now().uptimeNanoseconds + timeoutNanoseconds
    var rendered = screen.renderedText
    if forbidden(rendered) {
      throw ScreenWaitError.forbiddenStateObserved(rendered: rendered)
    }

    while DispatchTime.now().uptimeNanoseconds < deadline {
      let chunk = try readAvailableBytes(from: fileDescriptor)
      if !chunk.bytes.isEmpty {
        screen.feed(chunk.bytes)
        rendered = screen.renderedText
      }
      if forbidden(rendered) {
        throw ScreenWaitError.forbiddenStateObserved(rendered: rendered)
      }
      try await Task.sleep(nanoseconds: pollNanoseconds)
    }

    let finalChunk = try readAvailableBytes(from: fileDescriptor)
    if !finalChunk.bytes.isEmpty {
      screen.feed(finalChunk.bytes)
    }
    rendered = screen.renderedText
    if forbidden(rendered) {
      throw ScreenWaitError.forbiddenStateObserved(rendered: rendered)
    }
    return rendered
  }

  private static func collectDistinctBrailleBounds(
    on fileDescriptor: Int32,
    screen: inout PTYVisibleScreen,
    minimumCount: Int
  ) async throws -> [CellRect] {
    var bounds: [CellRect] = []

    func absorb(_ chunk: (bytes: [UInt8], reachedEOF: Bool)) -> [CellRect]? {
      if !chunk.bytes.isEmpty {
        screen.feed(chunk.bytes)
      }
      if let next = brailleBounds(in: screen.renderedText), bounds.last != next {
        bounds.append(next)
        if bounds.count >= minimumCount {
          return bounds
        }
      }
      return nil
    }

    if let collected = absorb(try readAvailableBytes(from: fileDescriptor)) {
      return collected
    }

    let readable = PTYReadableSource(fileDescriptor: fileDescriptor)
    var outcome: Result<[CellRect], any Error> = .failure(
      ScreenWaitError.timedOut(rendered: screen.renderedText)
    )
    for await _ in readable.events {
      let chunk: (bytes: [UInt8], reachedEOF: Bool)
      do {
        chunk = try readAvailableBytes(from: fileDescriptor)
      } catch {
        outcome = .failure(error)
        break
      }
      if let collected = absorb(chunk) {
        outcome = .success(collected)
        break
      }
      if chunk.reachedEOF {
        outcome = .failure(ScreenWaitError.timedOut(rendered: screen.renderedText))
        break
      }
    }
    await readable.cancel()
    return try outcome.get()
  }

  /// Awaits one frame's worth of PTY output, draining it into `screen`.
  ///
  /// Used to pace scripted drag input: the next byte sequence is written only
  /// once the runtime has actually responded to the previous one, so the
  /// input parser stamps the down/drag/up events at genuinely separated
  /// times — with no fixed wall-clock sleep between them.
  private static func waitForNextFrame(
    on fileDescriptor: Int32,
    screen: inout PTYVisibleScreen
  ) async throws {
    let readable = PTYReadableSource(fileDescriptor: fileDescriptor)
    var readError: (any Error)?
    for await _ in readable.events {
      do {
        let chunk = try readAvailableBytes(from: fileDescriptor)
        if !chunk.bytes.isEmpty {
          screen.feed(chunk.bytes)
          break
        }
        if chunk.reachedEOF {
          break
        }
      } catch {
        readError = error
        break
      }
    }
    await readable.cancel()
    if let readError {
      throw readError
    }
  }

  private static func readAvailableBytes(
    from fileDescriptor: Int32
  ) throws -> (bytes: [UInt8], reachedEOF: Bool) {
    var collected: [UInt8] = []

    while true {
      var buffer = Array(repeating: UInt8(0), count: 4096)
      let bytesRead = unsafe read(fileDescriptor, &buffer, buffer.count)

      if bytesRead > 0 {
        collected.append(contentsOf: buffer.prefix(Int(bytesRead)))
        continue
      }

      if bytesRead == 0 {
        return (collected, true)
      }

      if errno == EAGAIN || errno == EWOULDBLOCK {
        return (collected, false)
      }

      throw TerminalHostError.failedToReadWindowSize(errno: errno)
    }
  }
}

/// A `DispatchSource`-backed "the PTY has bytes" signal.
///
/// Replaces fixed-interval polling of a PTY master fd: `events` yields once
/// per readable edge (data available, or EOF). The caller MUST `await
/// cancel()` before closing the file descriptor — `cancel()` tears the source
/// down and waits until libdispatch has released its hold on the fd, which
/// avoids the trap that closing the fd under a live source would cause.
///
/// The source stays inside a mutex, including on Linux where Dispatch does
/// not declare read sources Sendable. The watchdog captures this checked
/// wrapper without transferring the source between isolation domains.
private final class PTYReadableSource: Sendable {
  let events: AsyncStream<Void>
  private let source = Mutex<(any DispatchSourceRead)?>(nil)
  private let cancelled = AsyncEvent()

  init(fileDescriptor: Int32, timeoutNanoseconds: UInt64 = 15_000_000_000) {
    let queue = DispatchQueue(label: "GalleryTabSwitchTests.ptyReadable")
    var streamContinuation: AsyncStream<Void>.Continuation!
    events = AsyncStream<Void> { streamContinuation = $0 }
    let continuation = streamContinuation!
    let cancelledEvent = cancelled

    source.withLock { storedSource in
      let source = DispatchSource.makeReadSource(
        fileDescriptor: fileDescriptor,
        queue: queue
      )
      source.setEventHandler {
        continuation.yield(())
      }
      source.setCancelHandler {
        continuation.finish()
        cancelledEvent.fire()
      }
      source.resume()
      storedSource = source
    }

    // Wall-clock safety net: a PTY wait must never outlive `timeoutNanoseconds`.
    // The consuming helpers break out of `for await _ in events` on the awaited
    // condition, a read error, or EOF — but if the condition never holds and the
    // runtime then goes idle (no further readable edges, and the PTY stays open
    // so no EOF arrives), the loop would otherwise suspend forever. Cancelling
    // the source finishes `events`, so the helper falls through to its default
    // `.timedOut` outcome instead of hanging. A normal `cancel()` before the
    // deadline makes this a no-op (DispatchSource cancellation is idempotent).
    // Reach the source through `self` rather than capturing the local: the
    // local is `any DispatchSourceRead`, which is non-Sendable on Linux.
    queue.asyncAfter(deadline: .now() + .nanoseconds(Int(timeoutNanoseconds))) { [self] in
      self.source.withLock { $0?.cancel() }
    }
  }

  /// Cancels the source and suspends until its cancel handler has run — i.e.
  /// until libdispatch has released the file descriptor.
  func cancel() async {
    source.withLock { $0?.cancel() }
    await cancelled.wait()
  }
}

private struct GallerySelectionSeedHarness: View {
  @State private var selection: GalleryView.GalleryTab
  @State private var isPaletteOpen = false

  init(initialSelection: GalleryView.GalleryTab) {
    _selection = State(initialValue: initialSelection)
  }

  var body: some View {
    GallerySelectionRuntimeBridge(
      selection: $selection,
      isPaletteOpen: $isPaletteOpen
    )
  }
}

private struct GallerySelectionRuntimeBridge: View {
  @Binding var selection: GalleryView.GalleryTab
  @Binding var isPaletteOpen: Bool

  var body: some View {
    galleryBody()
  }

  private func galleryBody() -> some View {
    ToolbarView {
      TabView(selection: $selection) {
        Tab("Counter", value: GalleryView.GalleryTab.counter) {
          CounterTab()
        }

        Tab("Todo", value: GalleryView.GalleryTab.todo) {
          TodoTab()
        }

        Tab("Text Input", value: GalleryView.GalleryTab.textInput) {
          TextInputTab()
        }

        Tab("Calculator", value: GalleryView.GalleryTab.calculator) {
          CalculatorTab()
        }

        Tab("Borders & Shapes", value: GalleryView.GalleryTab.bordersAndShapes) {
          BordersAndShapesTab()
        }

        Tab("Images", value: GalleryView.GalleryTab.images) {
          ImagesTab()
        }

        Tab("Animations", value: GalleryView.GalleryTab.animations) {
          AnimationsTab()
        }

        Tab("File Drop", value: GalleryView.GalleryTab.fileDrop) {
          FileDropTab()
        }

        Tab("Logo Breaker", value: GalleryView.GalleryTab.logo) {
          LogoTab()
        }
      }
      .tabViewStyle(.literalTabs)
      .toolbarItem(
        .init(
          title: "⌃K Palette",
          action: { openPalette() }
        )
      )
      .paletteCommand(
        name: "Switch to Counter",
        action: { selection = .counter }
      )
      .paletteCommand(
        name: "Switch to Todo",
        action: { selection = .todo }
      )
      .paletteCommand(
        name: "Switch to Text Input",
        action: { selection = .textInput }
      )
      .paletteCommand(
        name: "Switch to Calculator",
        action: { selection = .calculator }
      )
      .paletteCommand(
        name: "Switch to Borders & Shapes",
        action: { selection = .bordersAndShapes }
      )
      .paletteCommand(
        name: "Switch to Images",
        action: { selection = .images }
      )
      .paletteCommand(
        name: "Switch to Animations",
        action: { selection = .animations }
      )
      .paletteCommand(
        name: "Switch to File Drop",
        action: { selection = .fileDrop }
      )
      .paletteCommand(
        name: "Switch to Logo Breaker",
        action: { selection = .logo }
      )
    }
    .toolbarStyle(.defaultBottom)
    .paletteSheet("Command palette", isPresented: $isPaletteOpen)
    .focusedSceneValue(\.openGalleryPalette, { openPalette() })
  }

  private func openPalette() {
    isPaletteOpen = true
  }
}

private final class GalleryTabSwitchScriptedInput: TerminalInputReading {
  private let scriptedEvents: [InputEvent]

  init(events: [InputEvent]) {
    scriptedEvents = events
  }

  func inputEvents() -> AsyncStream<InputEvent> {
    AsyncStream { continuation in
      for event in scriptedEvents {
        continuation.yield(event)
      }
      continuation.finish()
    }
  }
}

private enum SGRMouseInputEncoding {
  case cells
  case pixels(width: Int, height: Int)

  func encodedCoordinates(for point: Point) -> (x: Int, y: Int) {
    switch self {
    case .cells:
      let cell = point.containingCell
      return (cell.x + 1, cell.y + 1)
    case .pixels(let width, let height):
      return (
        Int(((point.x + 0.5) * Double(width)).rounded()) + 1,
        Int(((point.y + 0.5) * Double(height)).rounded()) + 1
      )
    }
  }
}

private enum GalleryTabSwitchAwaitedInputStep {
  case event(InputEvent, delayNanoseconds: UInt64 = 0)
  case eventFrom(
    delayNanoseconds: UInt64 = 0,
    provider: @MainActor () -> InputEvent
  )
  /// Suspends the input script until `predicate` holds.
  ///
  /// Unlike a timeout poll, the predicate is re-evaluated only when the host
  /// presents a new frame (the host's `frameSignal.notify()`), never on a
  /// clock. A starved run loop therefore slows the test down instead of
  /// timing the wait out and continuing prematurely.
  case awaitCondition(predicate: @MainActor () -> Bool)
}

private actor GalleryTabSwitchWaitFailureRecorder {
  private var failure: StageBudgetExceeded?

  func record(_ failure: StageBudgetExceeded) {
    self.failure = failure
  }

  func requireNoFailure() throws {
    if let failure {
      throw failure
    }
  }
}

private final class GalleryTabSwitchAwaitedInputReader: TerminalInputReading {
  private let steps: [GalleryTabSwitchAwaitedInputStep]
  private let frameSignal: MainActorConditionSignal
  private let stageClock: ManualStageClock
  private let waitBudget: ProgressBudget
  private let waitFailure = GalleryTabSwitchWaitFailureRecorder()

  init(
    frameSignal: MainActorConditionSignal,
    stageClock: ManualStageClock,
    waitBudget: ProgressBudget = ProgressBudget(stages: 480),
    steps: [GalleryTabSwitchAwaitedInputStep]
  ) {
    self.frameSignal = frameSignal
    self.stageClock = stageClock
    self.waitBudget = waitBudget
    self.steps = steps
  }

  @MainActor
  func requireNoWaitFailure() async throws {
    try await waitFailure.requireNoFailure()
  }

  func inputEvents() -> AsyncStream<InputEvent> {
    AsyncStream { continuation in
      let steps = self.steps
      let frameSignal = self.frameSignal
      let stageClock = self.stageClock
      let waitBudget = self.waitBudget
      let waitFailure = self.waitFailure
      let task = Task { @MainActor in
        // Virtual clock: a step's delay advances the timestamp stamped onto
        // the event rather than being slept through, so drag-release velocity
        // is deterministic and independent of wall-clock pacing.
        var virtualClock = MonotonicInstant.now()
        for (index, step) in steps.enumerated() {
          switch step {
          case .event(let event, let delayNanoseconds):
            virtualClock = virtualClock.advanced(
              by: .nanoseconds(Int64(delayNanoseconds))
            )
            stageClock.advance()
            continuation.yield(restampedInputEvent(event, at: virtualClock))
          case .eventFrom(let delayNanoseconds, let provider):
            virtualClock = virtualClock.advanced(
              by: .nanoseconds(Int64(delayNanoseconds))
            )
            stageClock.advance()
            continuation.yield(restampedInputEvent(provider(), at: virtualClock))
          case .awaitCondition(let predicate):
            do {
              try await frameSignal.wait(
                until: predicate,
                for: "gallery tab-switch awaited input step \(index)",
                within: waitBudget,
                on: stageClock
              )
            } catch let failure as StageBudgetExceeded {
              await waitFailure.record(failure)
              continuation.finish()
              return
            } catch {
              continuation.finish()
              return
            }
          }
        }
        continuation.finish()
      }

      continuation.onTermination = { _ in
        task.cancel()
      }
    }
  }
}

/// Re-stamps a scripted mouse event with a virtual timestamp so the runtime's
/// gesture velocity tracker sees a deterministic inter-event interval. Non-mouse
/// events are returned unchanged.
private func restampedInputEvent(
  _ event: InputEvent,
  at timestamp: MonotonicInstant
) -> InputEvent {
  guard case .mouse(var mouseEvent) = event else {
    return event
  }
  mouseEvent.timestamp = timestamp
  return .mouse(mouseEvent)
}

private final class GalleryTabSwitchEmptySignals: SignalReading {
  func events() -> AsyncStream<String> {
    AsyncStream { continuation in
      continuation.finish()
    }
  }
}

private final class GalleryTabSwitchRecordingHost: TerminalHost {
  let surfaceSize: CellSize
  let capabilityProfile: TerminalCapabilityProfile = .previewUnicode
  let appearance: TerminalAppearance = .fallback
  let stageClock = ManualStageClock()
  private(set) var surfaces: [RasterSurface] = []
  /// Presented frames with consecutive duplicates dropped, maintained as they
  /// arrive rather than derived on read. Awaited predicates re-run on every
  /// presented frame and several of them ask for this, so deriving it per read
  /// walked the whole recording and compared whole `RasterSurface`s — every
  /// cell of every frame, on every frame, i.e. O(frames^2) in cell
  /// comparisons. The log only ever grows at the end, so one comparison per
  /// frame gives the same answer.
  private(set) var distinctSurfaces: [RasterSurface] = []
  private(set) var lastPresentedSurface: RasterSurface?

  /// Notified after every `present`, so an awaited input step can re-check its
  /// predicate the instant a new frame lands instead of polling under a timeout.
  let frameSignal = MainActorConditionSignal()

  init(size: CellSize) {
    surfaceSize = size
  }

  func enterSession() throws {}
  func exitSession() throws {}
  func writeInvalidatingBaseline(_: String) throws {}
  func clearScreen() throws {}
  func moveCursor(to _: CellPoint) throws {}

  @discardableResult
  func present(_ surface: RasterSurface) throws -> HostOutputMetrics {
    surfaces.append(surface)
    if distinctSurfaces.last != surface {
      distinctSurfaces.append(surface)
    }
    lastPresentedSurface = surface
    stageClock.advance()
    // The run loop only ever presents on the MainActor; `assumeIsolated`
    // bridges this nonisolated protocol witness to the MainActor-isolated
    // signal, and traps loudly rather than corrupting state if that ever
    // stops being true. Bind the (Sendable) signal to a local first so the
    // closure never has to capture the non-Sendable host itself.
    let frameSignal = self.frameSignal
    MainActor.assumeIsolated {
      frameSignal.notify()
    }
    return .init(bytesWritten: 0, linesTouched: 0, cellsChanged: 0, strategy: .fullRepaint)
  }
}

private final class GalleryDamageValidatingHost: TerminalHost, DamageAwareHost {
  let surfaceSize: CellSize
  let capabilityProfile: TerminalCapabilityProfile = .previewUnicode
  let appearance: TerminalAppearance = .fallback
  let stageClock = ManualStageClock()
  private(set) var surfaces: [RasterSurface] = []
  /// Presented frames with consecutive duplicates dropped, maintained as they
  /// arrive rather than derived on read. Awaited predicates re-run on every
  /// presented frame and several of them ask for this, so deriving it per read
  /// walked the whole recording and compared whole `RasterSurface`s — every
  /// cell of every frame, on every frame, i.e. O(frames^2) in cell
  /// comparisons. The log only ever grows at the end, so one comparison per
  /// frame gives the same answer.
  private(set) var distinctSurfaces: [RasterSurface] = []
  private(set) var damages: [HostDamage?] = []
  private(set) var lastPresentedSurface: RasterSurface?
  private var previousSurface: RasterSurface?

  /// Notified after every `present`, so awaited input can observe async frame
  /// commits without polling terminal output or host-specific escape streams.
  let frameSignal = MainActorConditionSignal()

  init(size: CellSize) {
    surfaceSize = size
  }

  func enterSession() throws {}
  func exitSession() throws {}
  func writeInvalidatingBaseline(_: String) throws {}
  func clearScreen() throws {}
  func moveCursor(to _: CellPoint) throws {}

  @discardableResult
  func present(_ surface: RasterSurface) throws -> HostOutputMetrics {
    try present(surface, damage: nil)
  }

  @discardableResult
  func present(
    _ surface: RasterSurface,
    damage: HostDamage?
  ) throws -> HostOutputMetrics {
    if let previousSurface {
      let expected = RasterSurfaceDamageDiff.diff(
        previous: previousSurface,
        current: surface
      ).map { HostDamage($0) }
      if damage != expected {
        Issue.record(
          """
          host-facing damage did not equal actual raster diff; \
          expected \(String(describing: expected)), got \(String(describing: damage))
          """
        )
      }
    }

    previousSurface = surface
    surfaces.append(surface)
    if distinctSurfaces.last != surface {
      distinctSurfaces.append(surface)
    }
    damages.append(damage)
    lastPresentedSurface = surface
    stageClock.advance()
    let frameSignal = self.frameSignal
    MainActor.assumeIsolated {
      frameSignal.notify()
    }
    return .init(bytesWritten: 0, linesTouched: 0, cellsChanged: 0, strategy: .fullRepaint)
  }
}

@MainActor
private final class GallerySurfaceCapture {
  var initialPhysicsSurface: RasterSurface?
  var prePaletteSurface: RasterSurface?
  var postDismissSurface: RasterSurface?
}

@MainActor
private final class GalleryPhysicsReleaseCapture {
  var surfaceCountAtPress = 0
  var observedGrab = false
  var observedDrag = false
  var surfaceCountAtRelease = 0
  var dragStart = Point.zero
  var dragEnd = Point.zero
}

@MainActor
private final class GalleryPhysicsSelectionCapture {
  var surfaceCountAtFirstPhysicsFrame = 0
  var overflowItemCenter = Point.zero
}

@MainActor
private final class GalleryCommandPaletteCapture {
  var paletteSurface: RasterSurface?
}

@MainActor
private final class GalleryPresentationLabCapture {
  var sheetCloseCenter = Point.zero
  var confirmResetCenter = Point.zero
}

private func containsSeedHarnessPaletteSurface(_ text: String) -> Bool {
  text.contains("Switch to Logo Breaker")
    || text.contains("No commands in the current scope.")
    || text.contains("Command palette")
}

private struct PTYVisibleScreen {
  private var size: CellSize
  private var cells: [[Character]]
  private var cursor = CellPoint.zero
  private var pendingBytes: [UInt8] = []

  init(size: CellSize) {
    self.size = size
    cells = Array(
      repeating: Array(repeating: " ", count: max(1, size.width)),
      count: max(1, size.height)
    )
  }

  var renderedText: String {
    cells
      .map { row in
        var endIndex = row.endIndex
        while endIndex > row.startIndex, row[row.index(before: endIndex)] == " " {
          endIndex = row.index(before: endIndex)
        }
        return String(row[..<endIndex])
      }
      .joined(separator: "\n")
  }

  mutating func feed(
    _ bytes: [UInt8]
  ) {
    pendingBytes.append(contentsOf: bytes)

    var index = 0
    while index < pendingBytes.count {
      let byte = pendingBytes[index]

      if byte == 0x1B {
        guard index + 1 < pendingBytes.count else {
          break
        }

        let next = pendingBytes[index + 1]
        if next == 0x5B {
          guard let consumed = consumeCSI(startingAt: index) else {
            break
          }
          index = consumed
          continue
        }

        if next == 0x5D || next == 0x5F {
          guard let consumed = consumeStringEscape(startingAt: index) else {
            break
          }
          index = consumed
          continue
        }

        index += 2
        continue
      }

      if byte == 0x0D {
        cursor.x = 0
        index += 1
        continue
      }

      if byte == 0x0A {
        cursor.x = 0
        cursor.y = min(max(0, size.height - 1), cursor.y + 1)
        index += 1
        continue
      }

      if byte < 0x20 {
        index += 1
        continue
      }

      if byte < 0x80 {
        write(Character(UnicodeScalar(Int(byte))!))
        index += 1
        continue
      }

      let sequenceLength = utf8SequenceLength(for: byte)
      guard index + sequenceLength <= pendingBytes.count else {
        break
      }
      let character =
        String(
          decoding: pendingBytes[index..<(index + sequenceLength)],
          as: UTF8.self
        ).first ?? "•"
      write(character)
      index += sequenceLength
    }

    if index > 0 {
      pendingBytes.removeFirst(index)
    }
  }

  private mutating func consumeCSI(
    startingAt startIndex: Int
  ) -> Int? {
    var index = startIndex + 2
    while index < pendingBytes.count {
      let byte = pendingBytes[index]
      if (0x40...0x7E).contains(byte) {
        let parameters = Array(pendingBytes[(startIndex + 2)..<index])
        applyCSI(parameters: parameters, command: byte)
        return index + 1
      }
      index += 1
    }
    return nil
  }

  private mutating func consumeStringEscape(
    startingAt startIndex: Int
  ) -> Int? {
    var index = startIndex + 2
    while index + 1 < pendingBytes.count {
      if pendingBytes[index] == 0x1B, pendingBytes[index + 1] == 0x5C {
        return index + 2
      }
      if pendingBytes[index] == 0x07 {
        return index + 1
      }
      index += 1
    }
    return nil
  }

  private mutating func applyCSI(
    parameters: [UInt8],
    command: UInt8
  ) {
    let parameterString = String(decoding: parameters, as: UTF8.self)
    let privateMode = parameterString.hasPrefix("?")
    let cleanedParameters =
      privateMode
      ? String(parameterString.dropFirst())
      : parameterString
    let values = cleanedParameters.split(separator: ";").compactMap { Int($0) }

    switch command {
    case 0x48, 0x66:  // H, f
      let row = max(1, values.first ?? 1) - 1
      let column = max(1, values.dropFirst().first ?? 1) - 1
      cursor = CellPoint(
        x: min(max(0, size.width - 1), column),
        y: min(max(0, size.height - 1), row)
      )
    case 0x4A:  // J
      if values.first == 2 || values.isEmpty {
        clearAll()
      }
    case 0x4B:  // K
      eraseToEndOfLine()
    case 0x43:  // C
      cursor.x = min(max(0, size.width - 1), cursor.x + max(1, values.first ?? 1))
    case 0x44:  // D
      cursor.x = max(0, cursor.x - max(1, values.first ?? 1))
    case 0x41:  // A
      cursor.y = max(0, cursor.y - max(1, values.first ?? 1))
    case 0x42:  // B
      cursor.y = min(max(0, size.height - 1), cursor.y + max(1, values.first ?? 1))
    case 0x47:  // G
      cursor.x = min(max(0, size.width - 1), max(1, values.first ?? 1) - 1)
    case 0x6D, 0x68, 0x6C:  // m, h, l
      return
    default:
      return
    }
  }

  private mutating func clearAll() {
    for row in cells.indices {
      for column in cells[row].indices {
        cells[row][column] = " "
      }
    }
    cursor = .zero
  }

  private mutating func eraseToEndOfLine() {
    guard cursor.y >= 0, cursor.y < cells.count else {
      return
    }
    let row = cursor.y
    guard cursor.x >= 0, cursor.x < cells[row].count else {
      return
    }
    for column in cursor.x..<cells[row].count {
      cells[row][column] = " "
    }
  }

  private mutating func write(
    _ character: Character
  ) {
    guard cursor.y >= 0, cursor.y < cells.count else {
      return
    }
    guard cursor.x >= 0, cursor.x < cells[cursor.y].count else {
      return
    }
    cells[cursor.y][cursor.x] = character
    cursor.x += 1
  }

  private func utf8SequenceLength(
    for byte: UInt8
  ) -> Int {
    switch byte {
    case 0xC0...0xDF:
      2
    case 0xE0...0xEF:
      3
    case 0xF0...0xF7:
      4
    default:
      1
    }
  }
}
