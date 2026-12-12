#if canImport(AppKit)
  import AppKit
  import SwiftUI
  import Testing

  // SwiftUI reference experiment 12 (STUI-1646): what `@Environment(\.dismiss)`
  // and `@Environment(\.isPresented)` do in a sheet, a popover, a nested sheet,
  // a navigation destination, an alert and a menu, and with nothing presented.
  //
  // Run (from the repository root):
  //
  //   SWIFTUI_REFERENCE_EXPERIMENTS=1 swiftly run swift test \
  //     --package-path LayoutsSwiftUI --filter Dismissal -j 6
  //
  // Every value in an `#expect` was observed on macOS 27.2.1 (26B131) with the
  // macOS 27.2 SDK; `SwiftUIReferenceHarness.swift` has the full environment.
  //
  // How the action is driven: a view's `body` reads the two environment values
  // and stores them in a log. The test then calls the stored `DismissAction`
  // outside every view update, as a button's action does. Only the cases that
  // measure the Escape key send a key event, and only those need the keyboard.
  //
  // How a presentation is observed: each `isPresented` or `item` binding logs
  // each write before it stores it, each `onDismiss` logs its call, and the
  // sheet count is the number of windows in the chain of `attachedSheet`.

  /// What the probe views read and what their bindings received, in order.
  @MainActor
  final class DismissLog {
    var events: [String] = []
    /// The newest action that each named view read.
    var actions: [String: DismissAction] = [:]
    /// The newest `isPresented` that each named view read.
    var isPresented: [String: Bool] = [:]
    /// Every `isPresented` that each named view read, oldest first.
    var isPresentedReads: [String: [Bool]] = [:]
    /// Presents or changes something through the probe's own state.
    var commands: [String: () -> Void] = [:]

    func note(_ event: String) { events.append(event) }

    /// Records what the view `name` read in its body.
    func read(_ name: String, _ dismiss: DismissAction, _ isPresented: Bool) {
      actions[name] = dismiss
      self.isPresented[name] = isPresented
      isPresentedReads[name, default: []].append(isPresented)
    }

    /// Calls the action that `name` read, between two marks, so the log shows
    /// what the call did before it returned.
    func callDismiss(of name: String) {
      note("call \(name)")
      actions[name]?()
      note("returned")
    }

    func take() -> [String] {
      defer { events.removeAll() }
      return events
    }

    /// A binding that logs each write under `name` before it stores it.
    func logged<Value>(_ name: String, _ binding: Binding<Value>) -> Binding<Value> {
      Binding(
        get: { binding.wrappedValue },
        set: { value in
          self.note("\(name)=\(value)")
          binding.wrappedValue = value
        })
    }
  }

  /// Reads the two values under `name`, and draws a line of text.
  private struct DismissReader: View {
    let name: String
    let log: DismissLog
    @Environment(\.dismiss) private var dismiss
    @Environment(\.isPresented) private var isPresented

    var body: some View {
      let _ = log.read(name, dismiss, isPresented)
      Text(name).padding()
    }
  }

  private struct DismissItem: Identifiable, CustomStringConvertible {
    let id: Int
    var description: String { "item\(id)" }
  }

  /// A sheet, with a reader in the presenter and a reader in the content. The
  /// content also reads the action through the presenter's own property.
  private struct SheetProbe: View {
    let log: DismissLog
    var isInteractiveDismissDisabled = false
    @State private var isShown = false
    @Environment(\.dismiss) private var presenterDismiss
    @Environment(\.isPresented) private var presenterIsPresented

    var body: some View {
      DismissReader(name: "presenter", log: log)
        .onAppear { log.commands["present"] = { isShown = true } }
        .sheet(
          isPresented: log.logged("sheet", $isShown), onDismiss: { log.note("onDismiss") }
        ) {
          // Written inline, as an app often does: this closure belongs to the
          // presenter, so it reads the presenter's properties.
          let _ = log.read("inline", presenterDismiss, presenterIsPresented)
          DismissReader(name: "content", log: log)
            .interactiveDismissDisabled(isInteractiveDismissDisabled)
        }
    }
  }

  private struct ItemSheetProbe: View {
    let log: DismissLog
    @State private var item: DismissItem?

    var body: some View {
      Text("presenter")
        .onAppear {
          log.commands["item1"] = { item = DismissItem(id: 1) }
          log.commands["item2"] = { item = DismissItem(id: 2) }
        }
        .sheet(item: log.logged("item", $item), onDismiss: { log.note("onDismiss") }) { item in
          DismissReader(name: item.description, log: log)
        }
    }
  }

  private struct PopoverProbe: View {
    let log: DismissLog
    @State private var isShown = false

    var body: some View {
      Text("presenter")
        .onAppear { log.commands["present"] = { isShown = true } }
        .popover(isPresented: log.logged("popover", $isShown)) {
          DismissReader(name: "content", log: log)
        }
    }
  }

  private struct NestedSheetProbe: View {
    let log: DismissLog
    @State private var isOuterShown = false

    private struct Outer: View {
      let log: DismissLog
      @State private var isInnerShown = false

      var body: some View {
        DismissReader(name: "outer", log: log)
          .onAppear { log.commands["present inner"] = { isInnerShown = true } }
          .sheet(
            isPresented: log.logged("inner sheet", $isInnerShown),
            onDismiss: { log.note("inner onDismiss") }
          ) {
            DismissReader(name: "inner", log: log)
          }
      }
    }

    var body: some View {
      Text("presenter")
        .onAppear { log.commands["present outer"] = { isOuterShown = true } }
        .sheet(
          isPresented: log.logged("outer sheet", $isOuterShown),
          onDismiss: { log.note("outer onDismiss") }
        ) {
          Outer(log: log)
        }
    }
  }

  /// What the navigation stack of a probe declares.
  enum ProbeStack: String, CaseIterable, Sendable {
    /// Only a root view.
    case plain
    /// A path binding, and no destination.
    case path
    /// A path binding, and a destination for its values.
    case valueDestination
    /// No path, and a destination that a Boolean presents.
    case flagDestination
    /// A path binding and both destinations.
    case all

    var hasValueDestination: Bool { self == .valueDestination || self == .all }
  }

  /// A navigation stack, alone or inside a sheet.
  private struct NavigationProbe: View {
    let log: DismissLog
    let isInSheet: Bool
    var declares = ProbeStack.all
    @State private var isSheetShown = false
    @State private var path: [Int] = []
    @State private var isFlagShown = false

    private var root: some View { DismissReader(name: "root", log: log) }

    private func pushed(_ value: Int) -> some View {
      DismissReader(name: "pushed\(value)", log: log)
    }

    private var flagged: some View { DismissReader(name: "flagged", log: log) }

    private var stack: some View {
      let path = log.logged("path", $path)
      let flag = log.logged("flag", $isFlagShown)
      return Group {
        switch declares {
        case .plain:
          NavigationStack { root }
        case .path:
          NavigationStack(path: path) { root }
        case .valueDestination:
          NavigationStack(path: path) {
            root.navigationDestination(for: Int.self, destination: pushed)
          }
        case .flagDestination:
          NavigationStack { root.navigationDestination(isPresented: flag) { flagged } }
        case .all:
          NavigationStack(path: path) {
            root.navigationDestination(for: Int.self, destination: pushed)
              .navigationDestination(isPresented: flag) { flagged }
          }
        }
      }
      .frame(width: 300, height: 200)
    }

    var body: some View {
      Group {
        if isInSheet {
          Text("presenter")
            .sheet(isPresented: log.logged("sheet", $isSheetShown)) { stack }
        } else {
          stack
        }
      }
      .onAppear {
        log.commands["present"] = { isSheetShown = true }
        log.commands["push 1"] = { path = [1] }
        log.commands["push 1 and 2"] = { path = [1, 2] }
        log.commands["show flag"] = { isFlagShown = true }
      }
    }
  }

  /// The two prompts that run an action and then close.
  enum ProbePrompt: String, CaseIterable, Sendable {
    case alert, confirmationDialog
  }

  /// A prompt, alone or presented from inside a sheet.
  private struct PromptProbe: View {
    let log: DismissLog
    let prompt: ProbePrompt
    let isInSheet: Bool
    @State private var isSheetShown = false
    @State private var isPromptShown = false

    /// A button in a view of its own, so that its reads are the prompt's.
    private struct ReadingButton: View {
      let log: DismissLog
      @Environment(\.dismiss) private var dismiss
      @Environment(\.isPresented) private var isPresented

      var body: some View {
        let _ = log.read("prompt action", dismiss, isPresented)
        Button("Go") { log.note("action") }
      }
    }

    @ViewBuilder private var source: some View {
      let isShown = log.logged("prompt", $isPromptShown)
      let reader = DismissReader(name: "source", log: log)
      switch prompt {
      case .alert:
        reader.alert("Prompt", isPresented: isShown) { ReadingButton(log: log) }
      case .confirmationDialog:
        reader.confirmationDialog("Prompt", isPresented: isShown) { ReadingButton(log: log) }
      }
    }

    var body: some View {
      Group {
        if isInSheet {
          Text("presenter").sheet(isPresented: log.logged("sheet", $isSheetShown)) { source }
        } else {
          source
        }
      }
      .onAppear {
        log.commands["present"] = { isSheetShown = true }
        log.commands["prompt"] = { isPromptShown = true }
      }
    }
  }

  /// A menu inside a sheet, with a reader among the menu's items.
  private struct MenuProbe: View {
    let log: DismissLog
    @State private var isShown = false

    private struct ReadingItem: View {
      let log: DismissLog
      @Environment(\.dismiss) private var dismiss
      @Environment(\.isPresented) private var isPresented

      var body: some View {
        let _ = log.read("menu item", dismiss, isPresented)
        Button("Close") { dismiss() }
      }
    }

    var body: some View {
      Text("presenter")
        .onAppear { log.commands["present"] = { isShown = true } }
        .sheet(isPresented: log.logged("sheet", $isShown)) {
          Menu("Menu") { ReadingItem(log: log) }.padding()
        }
    }
  }

  extension SwiftUIReferenceExperiments {
    @MainActor
    @Suite("9. The dismiss action and isPresented")
    struct Dismissal {
      private func open(
        _ log: DismissLog, @ViewBuilder _ content: () -> some View
      ) -> ProbeWindow<some View> {
        let probe = ProbeWindow(size: CGSize(width: 400, height: 300), content: content)
        probe.settle { log.commands.count }
        return probe
      }

      /// The number of sheets on the window, counting a sheet on a sheet.
      private func sheets(_ probe: ProbeWindow<some View>) -> Int {
        var count = 0
        var window = probe.window.attachedSheet
        while let sheet = window {
          count += 1
          window = sheet.attachedSheet
        }
        return count
      }

      private func settle(_ probe: ProbeWindow<some View>, _ log: DismissLog) {
        probe.settle(quiet: 0.8) { "\(sheets(probe)) \(log.events.count) \(log.actions.count)" }
      }

      private func run(_ command: String, _ probe: ProbeWindow<some View>, _ log: DismissLog) {
        log.commands[command]?()
        settle(probe, log)
      }

      private func dismiss(
        _ name: String, _ probe: ProbeWindow<some View>, _ log: DismissLog
      ) -> [String] {
        _ = log.take()
        log.callDismiss(of: name)
        settle(probe, log)
        return log.take()
      }

      private func report(_ line: String) {
        ReferenceExperiments.report("dismiss", line)
      }

      @Test func sheetContentDismissesTheSheet() {
        let log = DismissLog()
        let probe = open(log) { SheetProbe(log: log) }
        defer { probe.close() }
        run("present", probe, log)
        report(
          "sheet: sheets=\(sheets(probe)) presenter=\(log.isPresented["presenter"] as Any) "
            + "content=\(log.isPresented["content"] as Any) "
            + "inline=\(log.isPresented["inline"] as Any)")
        #expect(sheets(probe) == 1)
        #expect(log.isPresented["content"] == true)
        // The presenter is the root view of a window, and a window counts.
        #expect(log.isPresented["presenter"] == true)
        let events = dismiss("content", probe, log)
        report("sheet: dismiss from the content: \(events) sheets=\(sheets(probe))")
        #expect(events == ["call content", "sheet=false", "returned", "onDismiss"])
        #expect(sheets(probe) == 0)
        // The action is called again after the sheet has gone.
        let again = dismiss("content", probe, log)
        report("sheet: the same action called again: \(again)")
        #expect(again == ["call content", "sheet=false", "returned"])
        // An action from the first presentation, called in the second.
        let stale = log.actions["content"]
        run("present", probe, log)
        _ = log.take()
        log.note("call stale")
        stale?()
        log.note("returned")
        settle(probe, log)
        let kept = log.take()
        report("sheet: an action kept from the last presentation: \(kept) sheets=\(sheets(probe))")
        #expect(kept == ["call stale", "sheet=false", "returned", "onDismiss"])
        #expect(sheets(probe) == 0)
      }

      @Test func presenterActionReadInlineInTheSheetContent() {
        let log = DismissLog()
        let probe = open(log) { SheetProbe(log: log) }
        defer { probe.close() }
        run("present", probe, log)
        let inline = dismiss("inline", probe, log)
        report("inline: the presenter's own property: \(inline) sheets=\(sheets(probe))")
        #expect(inline == ["call inline", "returned"])
        #expect(sheets(probe) == 1)
        let presenter = dismiss("presenter", probe, log)
        report(
          "inline: a view in the presenter: \(presenter) sheets=\(sheets(probe)) "
            + "window visible=\(probe.window.isVisible)")
        #expect(presenter == ["call presenter", "returned"])
        #expect(sheets(probe) == 1)
      }

      @Test func itemSheetContentClearsTheItem() {
        let log = DismissLog()
        let probe = open(log) { ItemSheetProbe(log: log) }
        defer { probe.close() }
        run("item1", probe, log)
        let events = dismiss("item1", probe, log)
        report("item sheet: \(events) sheets=\(sheets(probe))")
        #expect(events == ["call item1", "item=nil", "returned", "onDismiss"])
        run("item1", probe, log)
        run("item2", probe, log)
        report("item sheet: replaced, read by \(log.actions.keys.sorted()) sheets=\(sheets(probe))")
        let stale = dismiss("item1", probe, log)
        report("item sheet: item 1's action while item 2 shows: \(stale) sheets=\(sheets(probe))")
        #expect(stale == ["call item1", "item=nil", "returned", "onDismiss"])
        #expect(sheets(probe) == 0)
      }

      @Test func popoverContentDismissesThePopover() {
        let log = DismissLog()
        let probe = open(log) { PopoverProbe(log: log) }
        defer { probe.close() }
        run("present", probe, log)
        report("popover: content=\(log.isPresented["content"] as Any)")
        let events = dismiss("content", probe, log)
        report("popover: \(events)")
        #expect(log.isPresented["content"] == true)
        // The second write is AppKit's report that the popover closed.
        #expect(events == ["call content", "popover=false", "returned", "popover=false"])
      }

      @Test func nestedSheets() {
        let log = DismissLog()
        let probe = open(log) { NestedSheetProbe(log: log) }
        defer { probe.close() }
        run("present outer", probe, log)
        run("present inner", probe, log)
        report(
          "nested: sheets=\(sheets(probe)) outer=\(log.isPresented["outer"] as Any) "
            + "inner=\(log.isPresented["inner"] as Any)")
        let inner = dismiss("inner", probe, log)
        report("nested: the inner content's action: \(inner) sheets=\(sheets(probe))")
        #expect(inner == ["call inner", "inner sheet=false", "returned", "inner onDismiss"])
        #expect(sheets(probe) == 1)
        run("present inner", probe, log)
        let before = sheets(probe)
        let outer = dismiss("outer", probe, log)
        report(
          "nested: the outer content's action with \(before) sheets: \(outer) "
            + "sheets=\(sheets(probe))")
        #expect(before == 2)
        #expect(
          outer == [
            "call outer", "outer sheet=false", "returned", "inner onDismiss", "outer onDismiss",
          ])
        #expect(sheets(probe) == 0)
      }

      @Test func nothingPresented() {
        let log = DismissLog()
        let probe = open(log) { SheetProbe(log: log) }
        defer { probe.close() }
        let events = dismiss("presenter", probe, log)
        report(
          "nothing: isPresented=\(log.isPresented["presenter"] as Any) \(events) "
            + "window visible=\(probe.window.isVisible)")
        // This window belongs to AppKit, so SwiftUI does not close it. In a
        // `WindowGroup`, the root view's action closes the window.
        #expect(log.isPresented["presenter"] == true)
        #expect(events == ["call presenter", "returned"])
        #expect(probe.window.isVisible)
      }

      @Test(arguments: [false, true])
      func interactiveDismissDisabled(isDisabled: Bool) {
        let log = DismissLog()
        let probe = open(log) {
          SheetProbe(log: log, isInteractiveDismissDisabled: isDisabled)
        }
        defer { probe.close() }
        let isKey = probe.activateAndMakeKey()
        run("present", probe, log)
        _ = log.take()
        if let sheet = probe.window.attachedSheet {
          for type in [NSEvent.EventType.keyDown, .keyUp] {
            let event = NSEvent.keyEvent(
              with: type, location: .zero, modifierFlags: [],
              timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: sheet.windowNumber,
              context: nil, characters: "\u{1B}", charactersIgnoringModifiers: "\u{1B}",
              isARepeat: false, keyCode: 53)!
            NSApp.sendEvent(event)
          }
        }
        settle(probe, log)
        let escape = log.take()
        report(
          "interactiveDismissDisabled(\(isDisabled)): active=\(isKey) Escape: \(escape) "
            + "sheets=\(sheets(probe))")
        #expect(escape == (isDisabled ? [] : ["sheet=false", "onDismiss"]))
        #expect(sheets(probe) == (isDisabled ? 1 : 0))
        if sheets(probe) == 0 { run("present", probe, log) }
        let events = dismiss("content", probe, log)
        report(
          "interactiveDismissDisabled(\(isDisabled)): dismiss(): \(events) sheets=\(sheets(probe))")
        #expect(events == ["call content", "sheet=false", "returned", "onDismiss"])
        #expect(sheets(probe) == 0)
      }

      @Test func navigationDestinations() {
        let log = DismissLog()
        let probe = open(log) { NavigationProbe(log: log, isInSheet: false) }
        defer { probe.close() }
        run("push 1", probe, log)
        #expect(log.isPresented["pushed1"] == true)
        let pushed = dismiss("pushed1", probe, log)
        report("navigation: the pushed view's action: \(pushed)")
        #expect(pushed == ["call pushed1", "path=[]", "returned"])
        run("push 1 and 2", probe, log)
        let covered = dismiss("pushed1", probe, log)
        report("navigation: the covered view's action: \(covered)")
        // The action removes the last value, not the value of its own view.
        #expect(covered == ["call pushed1", "path=[1]", "returned"])
        run("show flag", probe, log)
        #expect(log.isPresented["flagged"] == true)
        let flagged = dismiss("flagged", probe, log)
        report("navigation: the flagged view's action: \(flagged)")
        #expect(flagged == ["call flagged", "flag=false", "returned"])
      }

      /// The root of a stack in a sheet, with nothing pushed.
      @Test(arguments: ProbeStack.allCases)
      func navigationRootInsideASheet(declares: ProbeStack) {
        let log = DismissLog()
        let probe = open(log) { NavigationProbe(log: log, isInSheet: true, declares: declares) }
        defer { probe.close() }
        run("present", probe, log)
        let name = "navigation root in a sheet (\(declares.rawValue))"
        let reads = Set(log.isPresentedReads["root"] ?? []).map(String.init).sorted()
        report("\(name): root reads \(reads) sheets=\(sheets(probe))")
        let events = dismiss("root", probe, log)
        report("\(name): the root's action: \(events) sheets=\(sheets(probe))")
        // The root keeps the sheet's action, except inside the content of
        // `navigationDestination(for:)`.
        if declares.hasValueDestination {
          #expect(reads == ["false"])
          #expect(events == ["call root", "returned"])
          #expect(sheets(probe) == 1)
        } else {
          #expect(reads == ["true"])
          #expect(events == ["call root", "sheet=false", "returned"])
          #expect(sheets(probe) == 0)
        }
      }

      /// The root of a stack in a window, with nothing pushed.
      @Test(arguments: ProbeStack.allCases)
      func navigationRootInAWindow(declares: ProbeStack) {
        let log = DismissLog()
        let probe = open(log) { NavigationProbe(log: log, isInSheet: false, declares: declares) }
        defer { probe.close() }
        settle(probe, log)
        let reads = Set(log.isPresentedReads["root"] ?? []).map(String.init).sorted()
        let events = dismiss("root", probe, log)
        report(
          "navigation root in a window (\(declares.rawValue)): root reads \(reads), "
            + "its action: \(events)")
        #expect(reads == [String(!declares.hasValueDestination)])
        #expect(events == ["call root", "returned"])
      }

      @Test func aPushedViewInASheetPopsAndKeepsTheSheet() {
        let log = DismissLog()
        let probe = open(log) { NavigationProbe(log: log, isInSheet: true) }
        defer { probe.close() }
        run("present", probe, log)
        run("push 1", probe, log)
        let events = dismiss("pushed1", probe, log)
        report("navigation in a sheet: the pushed view's action: \(events) sheets=\(sheets(probe))")
        #expect(events == ["call pushed1", "path=[]", "returned"])
        #expect(sheets(probe) == 1)
      }

      @Test(arguments: ProbePrompt.allCases, [false, true])
      func promptActions(prompt: ProbePrompt, isInSheet: Bool) {
        let log = DismissLog()
        let probe = open(log) { PromptProbe(log: log, prompt: prompt, isInSheet: isInSheet) }
        defer { probe.close() }
        if isInSheet { run("present", probe, log) }
        run("prompt", probe, log)
        let name = "\(prompt.rawValue) (in a sheet: \(isInSheet))"
        report(
          "\(name): source=\(log.isPresented["source"] as Any) "
            + "action=\(log.isPresented["prompt action"] as Any) sheets=\(sheets(probe))")
        let events = dismiss("prompt action", probe, log)
        report("\(name): the action view's dismiss(): \(events) sheets=\(sheets(probe))")
        // The action is the one of the presentation around the presenter. The
        // prompt itself is not dismissed, unless it goes with that presentation.
        if isInSheet {
          #expect(events == ["call prompt action", "sheet=false", "returned", "prompt=false"])
          #expect(sheets(probe) == 0)
        } else {
          #expect(events == ["call prompt action", "returned"])
          #expect(sheets(probe) == 1)
        }
      }

      @Test func menuItemsInASheet() throws {
        let log = DismissLog()
        let probe = open(log) { MenuProbe(log: log) }
        defer { probe.close() }
        run("present", probe, log)
        let content = try #require(probe.window.attachedSheet?.contentView)
        func popUps(in view: NSView) -> [NSPopUpButton] {
          (view as? NSPopUpButton).map { [$0] } ?? view.subviews.flatMap { popUps(in: $0) }
        }
        let buttons = popUps(in: content)
        // Opening a menu runs a tracking loop until the menu closes. A timer in
        // the common run-loop modes reads the items and ends that loop.
        var titles: [String] = []
        for button in buttons {
          let timer = Timer(timeInterval: 0.8, repeats: false) { _ in
            MainActor.assumeIsolated {
              titles += button.menu?.items.map(\.title) ?? []
              button.menu?.cancelTracking()
            }
          }
          RunLoop.main.add(timer, forMode: .common)
          button.performClick(nil)
        }
        settle(probe, log)
        report(
          "menu in a sheet: buttons=\(buttons.count) items=\(titles) "
            + "isPresented=\(log.isPresented["menu item"] as Any) sheets=\(sheets(probe))")
        #expect(log.isPresented["menu item"] == true)
        let events = dismiss("menu item", probe, log)
        report("menu in a sheet: the item's dismiss(): \(events) sheets=\(sheets(probe))")
        #expect(events == ["call menu item", "sheet=false", "returned"])
        #expect(sheets(probe) == 0)
      }
    }
  }
#endif
