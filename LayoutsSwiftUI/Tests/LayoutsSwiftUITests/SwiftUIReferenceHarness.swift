#if canImport(AppKit)
  import AppKit
  import Darwin
  import Foundation
  import SwiftUI
  import Synchronization
  import Testing

  // Shared harness for the SwiftUI reference experiments (plan items V13, V14
  // and B2, and STUI-1646). They are in the `SwiftUIReference*Experiments.swift`
  // files beside this one. They measure what Apple's SwiftUI does, so that
  // SwiftTUI's `List`, lazy stacks, keyboard activation and dismiss action can
  // be compared with it. Each assertion pins a value that was observed by
  // running the test.
  //
  // Run all of them (from the repository root):
  //
  //   Scripts/check_swiftui_reference.sh
  //
  // Without `SWIFTUI_REFERENCE_EXPERIMENTS` the suite is skipped: the experiments
  // open windows on screen, make the test process the active application for
  // the keyboard and click cases, and assert values measured on one OS version.
  // Every run prints its raw measurements on lines that start with
  // `[swiftui-reference]`.
  //
  // The script checks the final summary against the discovered test count.
  // A suite scope also detects a normal process exit between experiments.
  //
  // Measured on macOS 27.2.1 (26B131), arm64, with Xcode 27.2 (27B52), the
  // macOS 27.2 SDK and Swift 6.4.3, in a logged-in session with two displays
  // at 2x (built-in, 1512 x 982 points; external, 2560 x 1440 points), legacy
  // 15-point scrollers shown, and "Keyboard navigation" off.
  //
  // The harness hosts a real SwiftUI view in an `NSHostingView` inside a real,
  // on-screen `NSWindow`, runs the AppKit event loop until a measurement stops
  // changing, and synthesizes mouse and key events that go through
  // `NSApplication.sendEvent(_:)`, the entry point the real event loop uses.
  // The windows open on the screen that has keyboard focus.

  /// The experiments open windows, take keyboard focus and assert values that
  /// were measured on one OS version. They run only on request.
  enum ReferenceExperiments {
    static let environmentKey = "SWIFTUI_REFERENCE_EXPERIMENTS"

    static var isEnabled: Bool {
      ProcessInfo.processInfo.environment[environmentKey] != nil
    }

    /// Prints one measurement line. The lines are the raw record of a run.
    static func report(_ experiment: String, _ line: String) {
      print("[swiftui-reference] \(experiment): \(line)")
    }
  }

  /// Parent of every reference experiment. Serialized: each experiment owns the
  /// key window and the event loop while it runs.
  @MainActor
  @Suite(
    "SwiftUI reference experiments",
    ExperimentRunScope(),
    .serialized,
    .timeLimit(.minutes(10)),
    .enabled(
      if: ReferenceExperiments.isEnabled,
      "Set SWIFTUI_REFERENCE_EXPERIMENTS=1. The experiments open windows and take keyboard focus."
    )
  )
  struct SwiftUIReferenceExperiments {}

  /// Counts what SwiftUI does with probe rows. A reference type that SwiftUI does
  /// not observe, so recording never invalidates a view.
  @MainActor
  final class ProbeRecorder {
    /// Element indices for which the row content closure ran, in call order.
    var closureCalls: [Int] = []
    /// Row indices whose `ProbeRow.init` ran, in call order.
    var inits: [Int] = []
    /// Row indices whose `ProbeRow.body` ran, in call order.
    var bodies: [Int] = []
    /// Row indices whose `onAppear` ran, in call order.
    var appears: [Int] = []
    /// Row indices whose `onDisappear` ran, in call order.
    var disappears: [Int] = []
    /// The last frame reported by `probeGeometry(into:)`, in SwiftUI's global
    /// coordinate space. `ProbeWindow.contentFrame(fromGlobal:)` converts it.
    var frame: CGRect?
    /// Element indices for which a wrapper row view's `body` ran. A wrapper is a
    /// row view that makes `ProbeRow`s in its body.
    var wrapperBodies: [Int] = []
    /// A free-form ordered log.
    var events: [String] = []

    var counts: ProbeCounts {
      ProbeCounts(
        closureCalls: closureCalls.count,
        distinctClosureCalls: Set(closureCalls).count,
        inits: inits.count,
        distinctInits: Set(inits).count,
        bodies: bodies.count,
        distinctBodies: Set(bodies).count,
        appears: appears.count,
        distinctAppears: Set(appears).count,
        disappears: disappears.count
      )
    }

    /// Rows that have appeared and not disappeared since.
    var liveRows: Set<Int> {
      var live: [Int: Int] = [:]
      for index in appears { live[index, default: 0] += 1 }
      for index in disappears { live[index, default: 0] -= 1 }
      return Set(live.filter { $0.value > 0 }.keys)
    }

    /// `min...max` of a list of row indices, or "none".
    static func span(_ indices: [Int]) -> String {
      guard let low = indices.min(), let high = indices.max() else { return "none" }
      return "\(low)...\(high)"
    }
  }

  struct ProbeCounts: Equatable, CustomStringConvertible {
    var closureCalls: Int
    var distinctClosureCalls: Int
    var inits: Int
    var distinctInits: Int
    var bodies: Int
    var distinctBodies: Int
    var appears: Int
    var distinctAppears: Int
    var disappears: Int

    var description: String {
      "closureCalls=\(closureCalls) (distinct \(distinctClosureCalls)), "
        + "inits=\(inits) (distinct \(distinctInits)), "
        + "bodies=\(bodies) (distinct \(distinctBodies)), "
        + "onAppear=\(appears) (distinct \(distinctAppears)), onDisappear=\(disappears)"
    }
  }

  /// A row of a known height that records its `init`, `body`, `onAppear` and
  /// `onDisappear`.
  struct ProbeRow: View {
    let index: Int
    let recorder: ProbeRecorder
    let height: CGFloat

    init(_ index: Int, recorder: ProbeRecorder, height: CGFloat = 20) {
      self.index = index
      self.recorder = recorder
      self.height = height
      recorder.inits.append(index)
    }

    var body: some View {
      let _ = recorder.bodies.append(index)
      Text("Row \(index)")
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: height)
        .onAppear { recorder.appears.append(index) }
        .onDisappear { recorder.disappears.append(index) }
    }
  }

  struct ProbeItem: Identifiable, Hashable {
    let id: Int

    static func make(_ count: Int) -> [ProbeItem] {
      (0..<count).map(ProbeItem.init(id:))
    }
  }

  extension View {
    /// Records the view's own frame (the size it took and where its parent put
    /// it) in `recorder.frame`.
    func probeGeometry(into recorder: ProbeRecorder) -> some View {
      onGeometryChange(for: CGRect.self) { proxy in
        proxy.frame(in: .global)
      } action: { newValue in
        recorder.frame = newValue
      }
    }
  }

  /// The test runner can exit between windows. Track the scope of the
  /// suite, including filtered runs, independently of AppKit's main actor.
  private struct ExperimentRunScope: SuiteTrait, TestScoping {
    static let active = Atomic<Bool>(false)

    func provideScope(
      for test: Test,
      testCase _: Test.Case?,
      performing function: @concurrent @Sendable () async throws -> Void
    ) async throws {
      guard atexit(checkExperimentExit) == 0 else {
        Issue.record("Could not install the SwiftUI reference completion check.")
        return
      }
      Self.active.store(true, ordering: .releasing)
      defer { Self.active.store(false, ordering: .releasing) }
      try await function()
    }
  }

  // An exit callback can run on any thread. Avoid actor-isolated callbacks
  // and write directly to stderr before terminating without further hooks.
  private func checkExperimentExit() {
    guard ExperimentRunScope.active.load(ordering: .acquiring) else { return }
    let open = ProbeRunGuard.openWindows.load(ordering: .relaxed)
    let stack = Thread.callStackSymbols.prefix(24).joined(separator: "\n")
    let message = "[swiftui-reference] Incomplete run with \(open) open windows.\n\(stack)\n"
    FileHandle.standardError.write(Data(message.utf8))
    _exit(EXIT_FAILURE)
  }

  /// Refuse external requests to quit while the experiments own the window.
  @MainActor
  final class ProbeRunGuard: NSObject, NSApplicationDelegate {
    static let shared = ProbeRunGuard()
    /// The number of experiment windows that are open. The exit hook reads it.
    nonisolated static let openWindows = Atomic<Int>(0)
    private var isInstalled = false

    func install() {
      guard !isInstalled else { return }
      isInstalled = true
      if NSApp.delegate == nil {
        NSApp.delegate = self
      }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
      ReferenceExperiments.report("harness", "refused a request to terminate the test process")
      Issue.record("Something asked the test process to terminate during an experiment.")
      return .terminateCancel
    }
  }

  /// Hosts a SwiftUI view in a real window on screen.
  @MainActor
  final class ProbeWindow<Content: View> {
    let window: NSWindow
    let host: NSHostingView<Content>

    /// - Parameter sizingOptions: `[]` keeps the window at `size`, so the root
    ///   view is proposed exactly the window's content size. The AppKit default
    ///   (`[.minSize, .intrinsicContentSize, .maxSize]`) lets the root view's
    ///   ideal size resize the window.
    init(
      size: CGSize,
      sizingOptions: NSHostingSizingOptions = [],
      @ViewBuilder content: () -> Content
    ) {
      let app = NSApplication.shared
      if app.activationPolicy() != .accessory {
        app.setActivationPolicy(.accessory)
      }
      ProbeRunGuard.shared.install()
      ProbeRunGuard.openWindows.add(1, ordering: .relaxed)
      host = NSHostingView(rootView: content())
      host.sizingOptions = sizingOptions
      window = NSWindow(
        contentRect: NSRect(origin: .zero, size: size),
        styleMask: [.titled],
        backing: .buffered,
        defer: false
      )
      window.isReleasedWhenClosed = false
      window.contentView = host
      window.setContentSize(size)
      if let visible = NSScreen.main?.visibleFrame {
        window.setFrameTopLeftPoint(NSPoint(x: visible.minX + 40, y: visible.maxY - 40))
      }
      window.orderFrontRegardless()
      host.layoutSubtreeIfNeeded()
      window.displayIfNeeded()
    }

    func close() {
      window.orderOut(nil)
      window.contentView = nil
      window.close()
      ProbeRunGuard.openWindows.subtract(1, ordering: .relaxed)
    }

    /// Converts a frame that SwiftUI reported in its global coordinate space to
    /// the hosting view's coordinates (origin at the top-left corner of the
    /// window's content, y down). SwiftUI's global space starts at the top-left
    /// corner of the window frame, above the title bar.
    func contentFrame(fromGlobal frame: CGRect) -> CGRect {
      frame.offsetBy(dx: 0, dy: -(window.frame.height - host.frame.height))
    }

    // MARK: Event loop

    /// Runs one slice of the AppKit event loop: waits up to `slice` for an event
    /// and dispatches it. Run-loop sources, timers and observers fire as usual.
    func step(_ slice: TimeInterval = 0.005) {
      let event = NSApp.nextEvent(
        matching: .any,
        until: Date(timeIntervalSinceNow: slice),
        inMode: .default,
        dequeue: true
      )
      if let event {
        NSApp.sendEvent(event)
      }
    }

    /// Runs the event loop for a fixed time. Used only to hold an input (a key or
    /// a mouse button) down for a known duration.
    func pump(for duration: TimeInterval) {
      let deadline = Date(timeIntervalSinceNow: duration)
      while Date() < deadline {
        step()
      }
    }

    /// Runs the event loop until `condition` holds. Returns `false` on timeout.
    @discardableResult
    func waitUntil(timeout: TimeInterval = 5, _ condition: () -> Bool) -> Bool {
      let deadline = Date(timeIntervalSinceNow: timeout)
      while !condition() {
        if Date() >= deadline { return false }
        step()
      }
      return true
    }

    /// Runs the event loop until `sample` returns the same value for `quiet`
    /// seconds, and returns that value. Bounded by `timeout`.
    @discardableResult
    func settle<Value: Equatable>(
      quiet: TimeInterval = 0.3,
      timeout: TimeInterval = 10,
      _ sample: () -> Value
    ) -> Value {
      let deadline = Date(timeIntervalSinceNow: timeout)
      var last = sample()
      var lastChange = Date()
      while Date() < deadline {
        step()
        let current = sample()
        if current != last {
          last = current
          lastChange = Date()
        } else if Date().timeIntervalSince(lastChange) >= quiet {
          break
        }
      }
      return last
    }

    // MARK: View lookup

    func descendants<ViewType: NSView>(of type: ViewType.Type) -> [ViewType] {
      var found: [ViewType] = []
      func visit(_ view: NSView) {
        if let match = view as? ViewType { found.append(match) }
        for subview in view.subviews { visit(subview) }
      }
      visit(host)
      return found
    }

    // MARK: Scrolling

    /// The first `NSScrollView` under the hosting view. On macOS 27.2 both
    /// `ScrollView` (`HostingScrollView`) and `List` (`ListCoreScrollView`) are
    /// backed by one.
    var scrollView: NSScrollView? {
      descendants(of: NSScrollView.self).first
    }

    /// The content offset: the distance from the top of the document to the top
    /// of the visible area.
    var scrollOffset: CGFloat {
      scrollView?.contentView.bounds.origin.y ?? .nan
    }

    /// Moves the clip view so that the visible area starts `offset` points below
    /// the top of the document, as dragging the scroller would.
    func scroll(to offset: CGFloat) {
      guard let scrollView else { return }
      scrollView.contentView.scroll(to: NSPoint(x: 0, y: offset))
      scrollView.reflectScrolledClipView(scrollView.contentView)
    }

    // MARK: Activation and focus

    /// Asks the system to make this process active and the window key, as a
    /// user's click on the window would. Returns whether the window is key.
    @discardableResult
    func activateAndMakeKey(timeout: TimeInterval = 3) -> Bool {
      NSApp.activate(ignoringOtherApps: true)
      window.makeKeyAndOrderFront(nil)
      return waitUntil(timeout: timeout) { NSApp.isActive && window.isKeyWindow }
    }

    // MARK: Synthesized input

    private func mouseEvent(
      _ type: NSEvent.EventType,
      at point: NSPoint,
      clickCount: Int = 1
    ) -> NSEvent {
      NSEvent.mouseEvent(
        with: type,
        location: point,
        modifierFlags: [],
        timestamp: ProcessInfo.processInfo.systemUptime,
        windowNumber: window.windowNumber,
        context: nil,
        eventNumber: 0,
        clickCount: clickCount,
        pressure: type == .leftMouseUp ? 0 : 1
      )!
    }

    /// Sends a left mouse-down at `point` (window coordinates), holds for `hold`
    /// seconds while the event loop runs, then sends the mouse-up.
    ///
    /// The mouse-up is posted to the application's event queue by a timer in the
    /// common run-loop modes, so it also ends an AppKit mouse-tracking loop that
    /// the mouse-down may start (`NSTableView` runs one).
    func click(at point: NSPoint, hold: TimeInterval = 0.05) {
      let down = mouseEvent(.leftMouseDown, at: point)
      let up = mouseEvent(.leftMouseUp, at: point)
      let poster = DeferredEventPoster(event: up)
      let timer = Timer(
        timeInterval: hold,
        target: poster,
        selector: #selector(DeferredEventPoster.fire(_:)),
        userInfo: nil,
        repeats: false
      )
      RunLoop.main.add(timer, forMode: .common)
      NSApp.sendEvent(down)
      waitUntil(timeout: hold + 2) { poster.posted }
      // Dispatch the mouse-up if a tracking loop did not consume it.
      pump(for: 0.05)
    }

    /// Sends a left mouse-down at `point` (window coordinates) and returns.
    func mouseDown(at point: NSPoint) {
      NSApp.sendEvent(mouseEvent(.leftMouseDown, at: point))
    }

    /// Sends a left mouse-up at `point` (window coordinates) and returns.
    func mouseUp(at point: NSPoint) {
      NSApp.sendEvent(mouseEvent(.leftMouseUp, at: point))
    }

    /// The center of `view`, in window coordinates.
    func center(of view: NSView) -> NSPoint {
      view.convert(NSPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil)
    }

    func keyEvent(
      _ type: NSEvent.EventType,
      keyCode: UInt16,
      characters: String,
      modifiers: NSEvent.ModifierFlags = []
    ) -> NSEvent {
      NSEvent.keyEvent(
        with: type,
        location: .zero,
        modifierFlags: modifiers,
        timestamp: ProcessInfo.processInfo.systemUptime,
        windowNumber: window.windowNumber,
        context: nil,
        characters: characters,
        charactersIgnoringModifiers: characters,
        isARepeat: false,
        keyCode: keyCode
      )!
    }

    /// Sends a key-down through `NSApplication.sendEvent(_:)`.
    func keyDown(_ key: ProbeKey) {
      NSApp.sendEvent(
        keyEvent(
          .keyDown, keyCode: key.keyCode, characters: key.characters, modifiers: key.modifiers))
    }

    /// Sends a key-up through `NSApplication.sendEvent(_:)`.
    func keyUp(_ key: ProbeKey) {
      NSApp.sendEvent(
        keyEvent(.keyUp, keyCode: key.keyCode, characters: key.characters, modifiers: key.modifiers)
      )
    }

    /// Delivers one scroll-wheel event of `deltaY` points (positive moves
    /// towards later rows) to the view under `point` (window coordinates).
    ///
    /// The event is an `NSEvent` made from a Quartz scroll-wheel event. Such an
    /// event carries no window, so `NSApplication.sendEvent(_:)` drops it. The
    /// harness does what `NSWindow.sendEvent(_:)` does with a scroll-wheel
    /// event: it hit-tests the content view and calls `scrollWheel(with:)` on
    /// the view it finds.
    func scrollWheel(deltaY: Int32, at point: NSPoint) {
      guard
        let cgEvent = CGEvent(
          scrollWheelEvent2Source: nil,
          units: .pixel,
          wheelCount: 1,
          wheel1: -deltaY,
          wheel2: 0,
          wheel3: 0
        ),
        let event = NSEvent(cgEvent: cgEvent),
        let contentView = window.contentView,
        let target = contentView.hitTest(contentView.convert(point, from: nil))
      else { return }
      target.scrollWheel(with: event)
    }
  }

  /// Posts one event to the application's event queue when its timer fires.
  @MainActor
  final class DeferredEventPoster: NSObject {
    private let event: NSEvent
    private(set) var posted = false

    init(event: NSEvent) {
      self.event = event
    }

    @objc func fire(_ timer: Timer) {
      NSApp.postEvent(event, atStart: false)
      posted = true
    }
  }

  struct ProbeKey {
    var keyCode: UInt16
    var characters: String
    var modifiers: NSEvent.ModifierFlags = []

    static let space = ProbeKey(keyCode: 49, characters: " ")
    static let returnKey = ProbeKey(keyCode: 36, characters: "\r")
    static let tab = ProbeKey(keyCode: 48, characters: "\t")
    static let downArrow = ProbeKey(
      keyCode: 125,
      characters: String(UnicodeScalar(NSDownArrowFunctionKey)!),
      modifiers: [.numericPad, .function]
    )
  }
#endif
