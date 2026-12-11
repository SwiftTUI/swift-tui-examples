#if canImport(AppKit)
  import AppKit
  import SwiftUI
  import Testing

  // SwiftUI reference experiment 8 (plan item B2): does a keyboard activation of
  // a `Button` set `configuration.isPressed`, and when does the action run?
  //
  // Run (from the repository root):
  //
  //   SWIFTUI_REFERENCE_EXPERIMENTS=1 swiftly run swift test \
  //     --package-path LayoutsSwiftUI --filter KeyboardActivation -j 6
  //
  // Every value in an `#expect` was observed on macOS 27.2.1 (26B131) with the
  // macOS 27.2 SDK; `SwiftUIReferenceHarness.swift` has the full environment.
  //
  // How the input is driven: the test process becomes the active application
  // and the window becomes key (`NSApp.activate`, `makeKeyAndOrderFront`). Key
  // events are `NSEvent.keyEvent(...)` values and mouse events are
  // `NSEvent.mouseEvent(...)` values, sent through `NSApplication.sendEvent(_:)`.
  // No test calls a button's action directly.
  //
  // Limit: this Mac has "Keyboard navigation" off (System Settings > Keyboard;
  // `defaults read -g AppleKeyboardUIMode` is 0). macOS then gives a `Button` no
  // keyboard focus, so "Space on a focused button" cannot happen here. The test
  // `spaceAndReturnOnAFocusedButton` asserts what was observed with the setting
  // off. With the setting on it runs the focused case and prints the sequence,
  // but asserts nothing about it, because that sequence was never observed.
  //
  // The iOS half of this experiment is a UI test that runs in an iOS Simulator:
  // `../iOSKeyboardActivationProbe/run.sh`.

  /// An ordered, timestamped log of what a button and the test driver did.
  @MainActor
  final class PressLog {
    struct Entry {
      var time: TimeInterval
      var what: String
    }

    private let start = ProcessInfo.processInfo.systemUptime
    var entries: [Entry] = []
    var setFocus: ((Bool) -> Void)?

    func note(_ what: String) {
      entries.append(Entry(time: ProcessInfo.processInfo.systemUptime - start, what: what))
    }

    var sequence: [String] { entries.map(\.what) }

    var timeline: String {
      entries.map { String(format: "%.3f %@", $0.time, $0.what) }.joined(separator: " | ")
    }

    func time(of what: String) -> TimeInterval? {
      entries.first { $0.what == what }?.time
    }
  }

  /// Logs every `configuration.isPressed` value SwiftUI gives it.
  struct PressLoggingButtonStyle: ButtonStyle {
    let log: PressLog

    func makeBody(configuration: Configuration) -> some View {
      let _ = log.note("isPressed=\(configuration.isPressed)")
      configuration.label
        .frame(width: 160, height: 80)
        .background(configuration.isPressed ? Color.red : Color.blue)
    }
  }

  private enum PressProbeKind {
    /// A plain button bound to a `@FocusState`.
    case focusBound
    /// The same button with `.focusable()` applied.
    case focusableModifier
    /// A button with `.keyboardShortcut(.defaultAction)`.
    case defaultAction
    /// A button with `.keyboardShortcut(.space, modifiers: [])`.
    case spaceShortcut
  }

  private struct PressProbe: View {
    let log: PressLog
    let kind: PressProbeKind
    @FocusState private var isFocused: Bool

    var body: some View {
      let button = Button("Go") { log.note("action") }
        .buttonStyle(PressLoggingButtonStyle(log: log))
      switch kind {
      case .focusBound:
        button
          .focused($isFocused)
          .onChange(of: isFocused) { _, newValue in log.note("focused=\(newValue)") }
          .onAppear { log.setFocus = { isFocused = $0 } }
      case .focusableModifier:
        button
          .focusable()
          .focused($isFocused)
          .onChange(of: isFocused) { _, newValue in log.note("focused=\(newValue)") }
          .onAppear { log.setFocus = { isFocused = $0 } }
      case .defaultAction:
        button.keyboardShortcut(.defaultAction)
      case .spaceShortcut:
        button.keyboardShortcut(.space, modifiers: [])
      }
    }
  }

  extension SwiftUIReferenceExperiments {
    /// Experiment 8. A keyboard-shortcut activation (Return on the default
    /// button) runs the action inside the key-down and never sets `isPressed`.
    /// A mouse click sets `isPressed` from mouse-down to mouse-up and runs the
    /// action at mouse-up, before `isPressed` goes back to `false`.
    @MainActor
    @Suite("8. Keyboard activation and configuration.isPressed")
    struct KeyboardActivation {
      /// How long a key or the mouse button is held down.
      static let hold: TimeInterval = 0.3

      private func makeProbe(_ kind: PressProbeKind, log: PressLog) -> ProbeWindow<some View> {
        ProbeWindow(size: CGSize(width: 300, height: 200)) {
          PressProbe(log: log, kind: kind)
        }
      }

      /// Sends key-down, holds, sends key-up, and logs each step.
      private func press(
        _ key: ProbeKey, named name: String, on probe: ProbeWindow<some View>, log: PressLog
      ) {
        log.note("\(name) down")
        probe.keyDown(key)
        log.note("\(name) down returned")
        probe.pump(for: Self.hold)
        log.note("\(name) up")
        probe.keyUp(key)
        log.note("\(name) up returned")
        probe.settle { log.entries.count }
      }

      @Test("Return on a default-action button")
      func returnOnDefaultActionButton() throws {
        let log = PressLog()
        let probe = makeProbe(.defaultAction, log: log)
        defer { probe.close() }
        probe.settle { log.entries.count }
        try #require(probe.activateAndMakeKey(), "the test window did not become key")

        press(.returnKey, named: "return", on: probe, log: log)
        ReferenceExperiments.report("exp8", "Return, default action: \(log.timeline)")

        // Observed on macOS 27.2.1: the action runs while the key-down is being
        // dispatched, before `sendEvent` returns. `makeBody` is never called
        // with `isPressed == true`: not during the 0.3 s hold, and not at
        // key-up. The only `makeBody` call is the first render.
        #expect(
          log.sequence == [
            "isPressed=false",
            "return down",
            "action",
            "return down returned",
            "return up",
            "return up returned",
          ])
      }

      @Test("Space on a button with keyboardShortcut(.space, modifiers: [])")
      func spaceOnSpaceShortcutButton() throws {
        let log = PressLog()
        let probe = makeProbe(.spaceShortcut, log: log)
        defer { probe.close() }
        probe.settle { log.entries.count }
        try #require(probe.activateAndMakeKey(), "the test window did not become key")

        press(.space, named: "space", on: probe, log: log)
        ReferenceExperiments.report("exp8", "Space, keyboard shortcut: \(log.timeline)")

        // Observed on macOS 27.2.1: the same as Return on the default button.
        // The action runs inside the key-down, and `isPressed` stays `false`.
        #expect(
          log.sequence == [
            "isPressed=false",
            "space down",
            "action",
            "space down returned",
            "space up",
            "space up returned",
          ])
      }

      @Test("A mouse click: down, hold, up")
      func mouseClick() throws {
        let log = PressLog()
        let probe = makeProbe(.focusBound, log: log)
        defer { probe.close() }
        probe.settle { log.entries.count }
        try #require(probe.activateAndMakeKey(), "the test window did not become key")
        let center = probe.center(of: probe.host)

        log.note("mouse down")
        probe.mouseDown(at: center)
        log.note("mouse down returned")
        probe.pump(for: Self.hold)
        log.note("mouse up")
        probe.mouseUp(at: center)
        log.note("mouse up returned")
        probe.settle { log.entries.count }
        ReferenceExperiments.report("exp8", "Mouse click: \(log.timeline)")

        // Observed on macOS 27.2.1: `isPressed` becomes `true` on the first
        // update after the mouse-down, stays `true` while the button is held,
        // and the action runs at mouse-up, before `isPressed` returns to
        // `false`.
        #expect(
          log.sequence == [
            "isPressed=false",
            "mouse down",
            "mouse down returned",
            "isPressed=true",
            "mouse up",
            "action",
            "mouse up returned",
            "isPressed=false",
          ])
        let pressed = try #require(log.time(of: "isPressed=true"))
        let down = try #require(log.time(of: "mouse down"))
        let released = try #require(log.entries.last { $0.what == "isPressed=false" }?.time)
        // Observed on macOS 27.2.1: pressed 0 to 3 ms after the mouse-down and
        // for the whole hold (0.30 to 0.31 s). The ranges allow for a busy
        // machine.
        #expect((0...0.1).contains(pressed - down))
        #expect((Self.hold...(Self.hold + 0.2)).contains(released - pressed))
      }

      @Test("Space and Return on a focused button")
      func spaceAndReturnOnAFocusedButton() throws {
        let log = PressLog()
        let probe = makeProbe(.focusBound, log: log)
        defer { probe.close() }
        probe.settle { log.entries.count }
        try #require(probe.activateAndMakeKey(), "the test window did not become key")

        // Ask for focus as a user would (Tab), then through `@FocusState`.
        log.note("tab")
        probe.keyDown(.tab)
        probe.keyUp(.tab)
        probe.settle { log.entries.count }
        log.note("set focus state")
        log.setFocus?(true)
        probe.settle { log.entries.count }
        press(.space, named: "space", on: probe, log: log)
        press(.returnKey, named: "return", on: probe, log: log)
        let keyboardNavigation = NSApp.isFullKeyboardAccessEnabled
        ReferenceExperiments.report(
          "exp8",
          "Focused button, keyboard navigation \(keyboardNavigation ? "on" : "off"): \(log.timeline)"
        )

        guard !keyboardNavigation else {
          // Not observed: this branch was never run. The sequence is printed
          // above for whoever runs the experiment with "Keyboard navigation" on.
          return
        }
        // Observed on macOS 27.2.1 with "Keyboard navigation" off: neither Tab
        // nor a `@FocusState` write gives the button focus, so Space and Return
        // do nothing. No action runs and `isPressed` never becomes `true`.
        #expect(
          log.sequence == [
            "isPressed=false",
            "tab",
            "set focus state",
            "space down",
            "space down returned",
            "space up",
            "space up returned",
            "return down",
            "return down returned",
            "return up",
            "return up returned",
          ])
      }

      @Test("Space and Return on a button made focusable with focusable()")
      func spaceAndReturnOnAFocusableButton() throws {
        let log = PressLog()
        let probe = makeProbe(.focusableModifier, log: log)
        defer { probe.close() }
        probe.settle { log.entries.count }
        try #require(probe.activateAndMakeKey(), "the test window did not become key")
        probe.settle { log.entries.count }
        log.setFocus?(true)
        probe.waitUntil(timeout: 2) { log.sequence.last == "focused=true" }

        press(.space, named: "space", on: probe, log: log)
        press(.returnKey, named: "return", on: probe, log: log)
        ReferenceExperiments.report("exp8", "focusable() button: \(log.timeline)")

        // Observed on macOS 27.2.1: `.focusable()` does give keyboard focus
        // (the `@FocusState` is `true` when Space is sent), but the focus is on
        // the modifier's own focus target, not on the button. Space and Return
        // run no action and `isPressed` never becomes `true`.
        let afterFocus = Array(log.sequence.drop { $0 != "space down" })
        #expect(log.sequence.contains("focused=true"))
        #expect(
          afterFocus == [
            "space down",
            "space down returned",
            "space up",
            "space up returned",
            "return down",
            "return down returned",
            "return up",
            "return up returned",
          ])
        #expect(!log.sequence.contains("action"))
        #expect(!log.sequence.contains("isPressed=true"))
      }
    }
  }
#endif
