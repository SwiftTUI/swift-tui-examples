import SwiftUI
import UIKit

// The app under test for the iOS half of SwiftUI reference experiment 8 (plan
// item B2). It shows one `Button` whose style logs every
// `configuration.isPressed` value it is given, and the log itself as text, so
// that a UI test can read it. The app also logs every hardware-key press and
// every touch that UIKit dispatches, and every focus change of UIKit's focus
// system. The log therefore shows that an input event arrived, when it
// arrived, and what SwiftUI did while UIKit dispatched it.
//
// Launch argument `-scenario default`: the button has
// `.keyboardShortcut(.defaultAction)`. `-scenario focus`: the button is bound
// to a `@FocusState`, and the log records the changes of that state.

/// An ordered log. Each entry ends in the milliseconds since the app started.
/// SwiftUI does not observe it, so writing to it never invalidates a view.
@MainActor
final class PressLog {
  static let shared = PressLog()

  private let start = ProcessInfo.processInfo.systemUptime
  private(set) var entries: [String] = []

  func note(_ what: String) {
    let milliseconds = Int(((ProcessInfo.processInfo.systemUptime - start) * 1000).rounded())
    entries.append("\(what)@\(milliseconds)")
  }

  var text: String {
    entries.joined(separator: " | ")
  }
}

/// Logs every `configuration.isPressed` value SwiftUI gives it.
struct PressLoggingButtonStyle: ButtonStyle {
  let log: PressLog

  func makeBody(configuration: Configuration) -> some View {
    let _ = log.note("isPressed=\(configuration.isPressed)")
    configuration.label
      .frame(width: 200, height: 100)
      .background(configuration.isPressed ? Color.red : Color.blue)
  }
}

struct ProbeView: View {
  let log: PressLog
  let scenario: String
  @FocusState private var isFocused: Bool

  var body: some View {
    VStack(spacing: 24) {
      button
      // The log is read again five times a second. The button is outside this
      // TimelineView, so the refresh does not evaluate the button's style.
      TimelineView(.periodic(from: .now, by: 0.2)) { _ in
        Text(log.text)
          .font(.caption2)
          .accessibilityIdentifier("log")
      }
    }
    .padding()
    .task {
      // After the first frames, so that the window is the key window.
      try? await Task.sleep(for: .seconds(1))
      log.note("UIKit focus system \(UIApplication.focusSystemState())")
    }
  }

  @ViewBuilder private var button: some View {
    let base = Button("Go") { log.note("action") }
      .buttonStyle(PressLoggingButtonStyle(log: log))
      .accessibilityIdentifier("go")
    if scenario == "focus" {
      base
        .focused($isFocused)
        .onChange(of: isFocused) { _, newValue in log.note("focused=\(newValue)") }
    } else {
      base.keyboardShortcut(.defaultAction)
    }
  }
}

extension UIApplication {
  /// Makes `sendEvent(_:)` log the start and the end of each hardware-key press
  /// and of each touch before UIKit dispatches the event. (A SwiftUI `App`
  /// makes the application object itself, so the probe exchanges the method
  /// implementations instead of subclassing `UIApplication`.)
  static func installEventLog() {
    guard
      let original = class_getInstanceMethod(UIApplication.self, #selector(sendEvent(_:))),
      let logging = class_getInstanceMethod(UIApplication.self, #selector(probeSendEvent(_:)))
    else { return }
    method_exchangeImplementations(original, logging)
  }

  /// Whether UIKit's focus system is on for the app's key window.
  static func focusSystemState() -> String {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    guard let window = scenes.compactMap(\.keyWindow).first else { return "no key window" }
    return UIFocusSystem.focusSystem(for: window) == nil ? "off" : "on"
  }

  @objc private func probeSendEvent(_ event: UIEvent) {
    var names: [String] = []
    if let pressesEvent = event as? UIPressesEvent {
      for press in pressesEvent.allPresses {
        let key = press.key.map { "key \($0.keyCode.rawValue)" } ?? "press \(press.type.rawValue)"
        switch press.phase {
        case .began: names.append("\(key) down")
        case .ended: names.append("\(key) up")
        default: break
        }
      }
    } else if event.type == .touches {
      for touch in event.allTouches ?? [] {
        switch touch.phase {
        case .began: names.append("touch down")
        case .ended: names.append("touch up")
        default: break
        }
      }
    }
    for name in names {
      PressLog.shared.note(name)
    }
    // After the exchange this selector names the original implementation.
    probeSendEvent(event)
    // An entry between "X" and "X dispatched" was made while UIKit dispatched
    // the event.
    for name in names {
      PressLog.shared.note("\(name) dispatched")
    }
  }
}

/// Logs every focus change of UIKit's focus system, whatever caused it.
@MainActor
final class FocusLogger: NSObject {
  static let shared = FocusLogger()

  func install() {
    NotificationCenter.default.addObserver(
      self, selector: #selector(focusDidUpdate(_:)),
      name: UIFocusSystem.didUpdateNotification, object: nil)
  }

  @objc private func focusDidUpdate(_ notification: Notification) {
    let context =
      notification.userInfo?[UIFocusSystem.focusUpdateContextUserInfoKey] as? UIFocusUpdateContext
    let next = context?.nextFocusedItem.map { String(describing: type(of: $0)) } ?? "nothing"
    PressLog.shared.note("UIKit focus on \(next)")
  }
}

@main
struct KeyboardActivationProbeApp: App {
  init() {
    UIApplication.installEventLog()
    FocusLogger.shared.install()
  }

  var body: some Scene {
    WindowGroup {
      ProbeView(
        log: PressLog.shared,
        scenario: UserDefaults.standard.string(forKey: "scenario") ?? "default"
      )
    }
  }
}
