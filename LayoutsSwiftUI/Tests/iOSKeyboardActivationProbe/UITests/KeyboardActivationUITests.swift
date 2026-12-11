import UIKit
import XCTest

// The iOS half of SwiftUI reference experiment 8 (plan item B2): does a
// keyboard activation of a SwiftUI `Button` set `configuration.isPressed` on
// iOS, and when does the action run? The macOS half is
// `../../LayoutsSwiftUITests/SwiftUIReferenceActivationExperiments.swift`.
//
// Run (from the repository root; needs Xcode, XcodeGen and an iOS Simulator
// runtime):
//
//   LayoutsSwiftUI/Tests/iOSKeyboardActivationProbe/run.sh
//   PROBE_DEVICE_TYPE="iPad Pro 13-inch (M5)" \
//     LayoutsSwiftUI/Tests/iOSKeyboardActivationProbe/run.sh
//
// Every asserted value was observed with Xcode 27.2 (27B52) in the iOS 27.2
// (24B8117) Simulator, on an "iPhone 18 Pro" and on an "iPad Pro 13-inch (M5)"
// device that `run.sh` had just made (default settings: Full Keyboard Access
// off).
//
// How the input is driven: the key events are hardware-keyboard events that
// XCUITest sends to the simulated device with
// `XCUIElement.typeKey(_:modifierFlags:)`. The app logs each one when UIKit
// dispatches it (`key 40` is Return, `key 43` is Tab, `key 44` is Space: the
// HID usage numbers). A touch is `XCUIElement.press(forDuration:)`. No test
// calls the button's action directly. The app logs what its button style and
// its action see, and the tests read that log from the screen.
//
// Limit: "Space on a focused button" was not measured. A SwiftUI `Button` gets
// no keyboard focus on iOS with the default settings (see
// `testTabSpaceAndReturnOnAPlainButton`). With Full Keyboard Access turned on
// in the simulator (`PROBE_FULL_KEYBOARD_ACCESS=1 run.sh`), UIKit's focus
// moves to the button for 1 to 30 ms at each synthesized key and then leaves
// again, Tab and Space no longer reach the app, and no action runs. That is
// not what a person with a real keyboard gets, so nothing is asserted for it.

final class KeyboardActivationUITests: XCTestCase {
  override func setUp() {
    continueAfterFailure = true
  }

  /// The Return key. `XCUIKeyboardKey.return` ("\r") delivers no key event to an
  /// iOS Simulator; a line feed delivers HID usage 40 (Return or Enter).
  private let returnKey = "\n"

  private var fullKeyboardAccess: Bool {
    ProcessInfo.processInfo.environment["PROBE_FULL_KEYBOARD_ACCESS"] == "1"
  }

  private var isPad: Bool {
    UIDevice.current.userInterfaceIdiom == .pad
  }

  @MainActor
  private func launch(scenario: String) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = ["-scenario", scenario]
    app.launch()
    XCTAssertTrue(app.staticTexts["log"].waitForExistence(timeout: 30), "the log is on screen")
    return app
  }

  /// Reads the log until two readings 0.5 s apart are equal and the app has
  /// logged the state of the focus system (1 s after its launch). Bounded.
  @MainActor
  private func settledLog(_ app: XCUIApplication) -> String {
    var last = app.staticTexts["log"].label
    for _ in 0..<20 {
      _ = XCTWaiter().wait(for: [XCTestExpectation(description: "pause")], timeout: 0.5)
      let current = app.staticTexts["log"].label
      if current == last, current.contains("UIKit focus system") { break }
      last = current
    }
    return last
  }

  /// The log's entries without their timestamps.
  private func entries(_ log: String) -> [String] {
    log.components(separatedBy: " | ").map { entry in
      entry.split(separator: "@").first.map(String.init) ?? entry
    }
  }

  /// The entries about the button, the key events and the touches. Left out:
  /// the entries of UIKit's focus system, and presses that are not keys. (On
  /// the iPad, the Tab key-down also carries a press of type 203, a value that
  /// the SDK does not name.)
  private func sequence(_ log: String) -> [String] {
    entries(log).filter { !$0.hasPrefix("UIKit focus") && !$0.hasPrefix("press ") }
  }

  /// The entries of UIKit's focus system.
  private func focusSystemEntries(_ log: String) -> [String] {
    entries(log).filter { $0.hasPrefix("UIKit focus") }
  }

  private func report(_ label: String, _ log: String) {
    print("[swiftui-reference] exp8 iOS (\(isPad ? "iPad" : "iPhone")): \(label): \(log)")
  }

  @MainActor
  func testReturnOnDefaultActionButton() {
    let app = launch(scenario: "default")
    _ = settledLog(app)
    app.typeKey(returnKey, modifierFlags: [])
    let log = settledLog(app)
    report("Return, default action", log)
    // Observed in the iOS 27.2 Simulator (iPhone and iPad): the action runs
    // while UIKit dispatches the key-down, 6 to 48 ms after the dispatch began.
    // `makeBody` is never called with `isPressed == true`. The only `makeBody`
    // call is the first render.
    XCTAssertEqual(
      sequence(log),
      [
        "isPressed=false",
        "key 40 down",
        "action",
        "key 40 down dispatched",
        "key 40 up",
        "key 40 up dispatched",
      ])
  }

  @MainActor
  func testTouchForComparison() {
    let app = launch(scenario: "default")
    _ = settledLog(app)
    app.buttons["go"].press(forDuration: 0.3)
    let log = settledLog(app)
    report("Touch, held 0.3 s", log)
    // Observed in the iOS 27.2 Simulator (iPhone and iPad): `isPressed` becomes
    // `true` on the first update after the touch-down (0 to 1 ms after its
    // dispatch), stays `true` while the finger is down, and the action runs
    // while UIKit dispatches the touch-up, before `isPressed` returns to
    // `false`.
    XCTAssertEqual(
      sequence(log),
      [
        "isPressed=false",
        "touch down",
        "touch down dispatched",
        "isPressed=true",
        "touch up",
        "action",
        "touch up dispatched",
        "isPressed=false",
      ])
  }

  @MainActor
  func testTabSpaceAndReturnOnAPlainButton() throws {
    let app = launch(scenario: "focus")
    _ = settledLog(app)
    app.typeKey(XCUIKeyboardKey.tab.rawValue, modifierFlags: [])
    _ = settledLog(app)
    app.typeKey(XCUIKeyboardKey.space.rawValue, modifierFlags: [])
    _ = settledLog(app)
    app.typeKey(returnKey, modifierFlags: [])
    let log = settledLog(app)
    report(
      "Tab, Space, Return on a plain button, Full Keyboard Access "
        + (fullKeyboardAccess ? "on" : "off"),
      log)
    if fullKeyboardAccess {
      throw XCTSkip("Nothing is asserted with Full Keyboard Access on. The log is printed above.")
    }
    // Observed in the iOS 27.2 Simulator (iPhone and iPad) with Full Keyboard
    // Access off: the app receives Tab, Space and Return, and nothing follows.
    // The `@FocusState` never becomes `true`, no action runs, and `isPressed`
    // never becomes `true`.
    XCTAssertEqual(
      sequence(log),
      [
        "isPressed=false",
        "key 43 down",
        "key 43 down dispatched",
        "key 43 up",
        "key 43 up dispatched",
        "key 44 down",
        "key 44 down dispatched",
        "key 44 up",
        "key 44 up dispatched",
        "key 40 down",
        "key 40 down dispatched",
        "key 40 up",
        "key 40 up dispatched",
      ])
    // Observed in the iOS 27.2 Simulator with Full Keyboard Access off: UIKit's
    // focus never moves to an item. On the iPhone the focus system is off. On the iPad it is on in some launches and off in others
    // (not deterministic), and its only updates are to "nothing".
    let focusMoves = focusSystemEntries(log).filter { $0.hasPrefix("UIKit focus on ") }
    XCTAssertEqual(Set(focusMoves).subtracting(["UIKit focus on nothing"]), [])
    if !isPad {
      XCTAssertEqual(focusSystemEntries(log), ["UIKit focus system off"])
    }
  }
}
