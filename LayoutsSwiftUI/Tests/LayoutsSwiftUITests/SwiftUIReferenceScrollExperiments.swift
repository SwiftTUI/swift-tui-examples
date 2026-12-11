#if canImport(AppKit)
  import AppKit
  import Observation
  import SwiftUI
  import Testing

  // SwiftUI reference experiments 5 and 6 (plan item V13): what happens to a
  // row's `@State`, and when `onAppear` and `onDisappear` run, as rows scroll
  // out of view and back, in a `List` and in a `LazyVStack` inside a
  // `ScrollView`.
  //
  // Run (from the repository root):
  //
  //   SWIFTUI_REFERENCE_EXPERIMENTS=1 swiftly run swift test \
  //     --package-path LayoutsSwiftUI --filter SwiftUIReferenceExperiments -j 6
  //
  // Every value in an `#expect` was observed on macOS 27.2.1 (26B131) with the
  // macOS 27.2 SDK; `SwiftUIReferenceHarness.swift` has the full environment.
  //
  // How the scrolling is driven: the test moves the clip view of the
  // `NSScrollView` that backs the `ScrollView` or the `List`
  // (`ProbeWindow.scroll(to:)`), as dragging the scroller does. One test
  // delivers scroll-wheel events instead (`ProbeWindow.scrollWheel(deltaY:at:)`)
  // and gets the same result.
  //
  // Geometry: the window content is 400 x 300 points. In the LazyVStack a row
  // is 20 points high with no spacing, so row `n` covers `20n ..< 20n + 20` and
  // 15 rows fill the window. In the List a row is 28 points high and the first
  // row starts at 10, so a measured row `n` covers `10 + 28n ..< 38 + 28n` and
  // rows 0...10 are visible at rest (row 10 in part).

  /// One scroll position and the lifecycle callbacks that ran on reaching it.
  struct ScrollStep: Equatable, CustomStringConvertible {
    var offset: CGFloat
    /// Rows whose `onAppear` ran, sorted.
    var appeared: [Int]
    /// Rows whose `onDisappear` ran, sorted.
    var disappeared: [Int]

    var description: String {
      "offset \(offset): appeared \(appeared) disappeared \(disappeared)"
    }
  }

  extension ProbeWindow {
    /// Makes one move for each offset in turn, lets the callbacks settle, and
    /// returns the steps on which a row appeared or disappeared. A step's
    /// `offset` is the offset the content was at once the move had settled.
    func trace(
      offsets: some Sequence<CGFloat>,
      recorder: ProbeRecorder,
      quiet: TimeInterval = 0.08,
      move: (CGFloat) -> Void
    ) -> [ScrollStep] {
      var steps: [ScrollStep] = []
      for offset in offsets {
        let appearsBefore = recorder.appears.count
        let disappearsBefore = recorder.disappears.count
        move(offset)
        settle(quiet: quiet) { [recorder.appears.count, recorder.disappears.count] }
        let appeared = recorder.appears[appearsBefore...].sorted()
        let disappeared = recorder.disappears[disappearsBefore...].sorted()
        if !appeared.isEmpty || !disappeared.isEmpty {
          steps.append(
            ScrollStep(offset: scrollOffset, appeared: appeared, disappeared: disappeared))
        }
      }
      return steps
    }

    /// Moves the clip view to each offset in turn (`scroll(to:)`).
    func trace(
      offsets: some Sequence<CGFloat>,
      recorder: ProbeRecorder,
      quiet: TimeInterval = 0.08
    ) -> [ScrollStep] {
      trace(offsets: offsets, recorder: recorder, quiet: quiet) { scroll(to: $0) }
    }
  }

  // MARK: Row state probes

  /// An observable value that a row can read in its body, so that a test can
  /// make every instantiated row evaluate its body again.
  @MainActor
  @Observable
  final class ProbeEpoch {
    var value = 0
  }

  @MainActor
  final class StateLog {
    struct Read: Equatable {
      var row: Int
      var count: Int
      var token: Int
    }

    /// `@State` values that a row's `body` saw, in order.
    var bodyReads: [Read] = []
    /// `@State` values that a row's `onAppear` saw, in order.
    var appearReads: [Read] = []
    var setters: [Int: (Int) -> Void] = [:]
    var disappears: [Int] = []
    var tokenDeinits: [Int] = []
    var nextToken = 0

    var activity: [Int] {
      [bodyReads.count, appearReads.count, disappears.count, tokenDeinits.count]
    }
  }

  /// A reference held in a row's `@State`. Its serial tells one state lifetime
  /// from the next, and its `deinit` tells when SwiftUI destroys the state.
  @MainActor
  final class StateToken {
    let serial: Int
    private let log: StateLog

    init(log: StateLog) {
      self.log = log
      serial = log.nextToken
      log.nextToken += 1
    }

    isolated deinit {
      log.tokenDeinits.append(serial)
    }
  }

  /// A row with two pieces of `@State`: a counter that a test sets through
  /// `StateLog.setters`, and a `StateToken`.
  struct StatefulRow: View {
    let index: Int
    let log: StateLog
    let epoch: ProbeEpoch?
    @State private var count: Int
    @State private var token: StateToken

    init(_ index: Int, log: StateLog, epoch: ProbeEpoch?) {
      self.index = index
      self.log = log
      self.epoch = epoch
      self.count = 0
      self.token = StateToken(log: log)
    }

    var body: some View {
      let _ = epoch?.value
      let _ = log.bodyReads.append(.init(row: index, count: count, token: token.serial))
      Text("Row \(index) count \(count)")
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 20)
        .onAppear {
          log.appearReads.append(.init(row: index, count: count, token: token.serial))
          log.setters[index] = { count = $0 }
        }
        .onDisappear { log.disappears.append(index) }
    }
  }

  enum StateContainer: String, CaseIterable {
    case list = "List"
    case lazyVStack = "LazyVStack in ScrollView"
  }

  enum ScrollAway: CustomStringConvertible {
    /// One jump to the offset.
    case jump(CGFloat)
    /// Page by page (290 points) until every row has appeared once.
    case throughEveryRow

    var description: String {
      switch self {
      case .jump(let offset): "jump to offset \(Int(offset))"
      case .throughEveryRow: "page through every row"
      }
    }
  }

  struct StateOutcome: CustomStringConvertible {
    var container: StateContainer
    var away: ScrollAway
    var rowCount: Int
    /// The state that row 3's body saw after the test set its counter to 42.
    var before: StateLog.Read?
    /// Whether row 3's `onDisappear` ran while it was scrolled out.
    var disappearedWhileAway: Bool
    /// Whether row 3's `StateToken` was deallocated while it was scrolled out.
    var stateDestroyedWhileAway: Bool
    /// How many distinct rows had appeared by the time of the return.
    var distinctRowsAppeared: Int
    /// Whether row 3's body ran because the row came back (before the epoch
    /// was changed).
    var bodyRanAgainOnReturn: Bool
    /// The state that row 3's `onAppear` saw on the return, if it ran.
    var appearReadOnReturn: StateLog.Read?
    /// The state that row 3's body saw after the return, once the epoch
    /// change forced the body to run. `nil` when the row does not read an epoch.
    var after: StateLog.Read?
    /// How many rows had a body evaluation, and so a `@State` of their own.
    var rowsWithState: Int
    /// How many of those rows' state tokens were deallocated by the end.
    var rowStatesDestroyed: Int

    var description: String {
      "\(container.rawValue), \(rowCount) rows, \(away): before=\(text(before)) "
        + "onDisappearWhileAway=\(disappearedWhileAway) "
        + "stateDestroyedWhileAway=\(stateDestroyedWhileAway) "
        + "distinctRowsAppeared=\(distinctRowsAppeared) "
        + "bodyRanAgainOnReturn=\(bodyRanAgainOnReturn) "
        + "onAppearReadOnReturn=\(text(appearReadOnReturn)) afterEpochChange=\(text(after)) "
        + "rowsWithState=\(rowsWithState) rowStatesDestroyed=\(rowStatesDestroyed)"
    }

    private func text(_ read: StateLog.Read?) -> String {
      read.map { "(count \($0.count), token \($0.token))" } ?? "none"
    }
  }

  /// Sets `@State` in row 3 (counter = 42), scrolls away, scrolls back to the
  /// top and reads row 3's state again.
  @MainActor
  func measureRowState(
    container: StateContainer,
    away: ScrollAway,
    rowCount: Int = 10_000,
    observesEpoch: Bool = true
  ) -> StateOutcome {
    let log = StateLog()
    let epoch = observesEpoch ? ProbeEpoch() : nil
    let row = 3
    let items = ProbeItem.make(rowCount)
    let probe = ProbeWindow(size: CGSize(width: 400, height: 300)) {
      switch container {
      case .list:
        List(items) { item in
          StatefulRow(item.id, log: log, epoch: epoch)
        }
      case .lazyVStack:
        ScrollView {
          LazyVStack(spacing: 0) {
            ForEach(items) { item in
              StatefulRow(item.id, log: log, epoch: epoch)
            }
          }
        }
      }
    }
    defer { probe.close() }
    probe.settle { log.activity }
    log.setters[row]?(42)
    probe.settle { log.activity }
    let before = log.bodyReads.last { $0.row == row }

    let disappearsBefore = log.disappears.count
    switch away {
    case .jump(let offset):
      probe.scroll(to: offset)
    case .throughEveryRow:
      var offset: CGFloat = 0
      var pages = 0
      while Set(log.appearReads.map(\.row)).count < rowCount && pages < 4000 {
        offset += 290
        pages += 1
        probe.scroll(to: offset)
        probe.settle(quiet: 0.02, timeout: 1) { log.activity }
      }
    }
    probe.settle { log.activity }
    let disappearedWhileAway = log.disappears[disappearsBefore...].contains(row)
    let destroyedWhileAway = before.map { log.tokenDeinits.contains($0.token) } ?? false
    let distinctRowsAppeared = Set(log.appearReads.map(\.row)).count

    let bodyReadsBeforeReturn = log.bodyReads.count
    let appearReadsBeforeReturn = log.appearReads.count
    probe.scroll(to: 0)
    probe.settle { log.activity }
    let bodyRanAgainOnReturn = log.bodyReads[bodyReadsBeforeReturn...].contains { $0.row == row }
    let appearReadOnReturn = log.appearReads[appearReadsBeforeReturn...].last { $0.row == row }
    var after: StateLog.Read?
    if let epoch {
      let bodyReadsBeforeEpoch = log.bodyReads.count
      epoch.value += 1
      probe.settle { log.activity }
      after = log.bodyReads[bodyReadsBeforeEpoch...].last { $0.row == row }
    }

    // A token that a body read is the one that SwiftUI stored as the row's
    // state. (Each `StatefulRow.init` makes a token; SwiftUI keeps the first.)
    let stateTokens = Set(log.bodyReads.map(\.token))
    let outcome = StateOutcome(
      container: container,
      away: away,
      rowCount: rowCount,
      before: before,
      disappearedWhileAway: disappearedWhileAway,
      stateDestroyedWhileAway: destroyedWhileAway,
      distinctRowsAppeared: distinctRowsAppeared,
      bodyRanAgainOnReturn: bodyRanAgainOnReturn,
      appearReadOnReturn: appearReadOnReturn,
      after: after,
      rowsWithState: stateTokens.count,
      rowStatesDestroyed: stateTokens.intersection(log.tokenDeinits).count
    )
    ReferenceExperiments.report("exp5", "\(outcome)")
    return outcome
  }

  extension SwiftUIReferenceExperiments {
    // MARK: - Experiment 5

    /// Experiment 5. Both containers keep a row's `@State` after the row
    /// scrolls out, at every distance tried, including after every one of
    /// 10,000 rows has been instantiated. SwiftUI does not destroy the state
    /// and does not run the row's body again when the row comes back.
    @MainActor
    @Suite("5. Row @State after the row scrolls out of view and back")
    struct RowStateAfterScroll {
      private func expectKept(_ outcome: StateOutcome) {
        // Observed on macOS 27.2.1: the body saw the counter the test set.
        #expect(outcome.before?.count == 42)
        // Observed on macOS 27.2.1: the token in `@State` is not deallocated
        // while the row is out of view.
        #expect(!outcome.stateDestroyedWhileAway)
        // Observed on macOS 27.2.1: the row's body does not run again when the
        // row comes back into view.
        #expect(!outcome.bodyRanAgainOnReturn)
        // Observed on macOS 27.2.1: after the return, a forced body evaluation
        // sees the same counter (42) and the same token.
        #expect(outcome.after == outcome.before)
      }

      @Test("LazyVStack in a ScrollView: one jump away and back")
      func lazyVStackJump() {
        // 81: row 3 (60..<80) is just out of view. 300: one screen. 3,000: ten
        // screens. 199,700: the end of 10,000 rows.
        for offset: CGFloat in [81, 300, 3000, 199_700] {
          let outcome = measureRowState(container: .lazyVStack, away: .jump(offset))
          expectKept(outcome)
          // Observed on macOS 27.2.1: `onDisappear` runs at every distance, and
          // `onAppear` runs again on the return and sees the kept state.
          #expect(outcome.disappearedWhileAway)
          #expect(outcome.appearReadOnReturn == outcome.before)
        }
      }

      @Test("List: one jump away and back")
      func listJump() {
        // 123: row 3 (94..<122) is just out of view. 300: one screen. 3,000: ten
        // screens. 279,000: past the end of 10,000 rows (the list clamps it).
        for offset: CGFloat in [123, 300, 3000, 279_000] {
          let outcome = measureRowState(container: .list, away: .jump(offset))
          expectKept(outcome)
          if offset == 123 {
            // Observed on macOS 27.2.1: one point out of view, the list has not
            // let go of the row: no `onDisappear`, and no `onAppear` on return.
            #expect(!outcome.disappearedWhileAway)
            #expect(outcome.appearReadOnReturn == nil)
          } else {
            // Observed on macOS 27.2.1: `onDisappear` runs, and `onAppear` runs
            // again on the return and sees the kept state.
            #expect(outcome.disappearedWhileAway)
            #expect(outcome.appearReadOnReturn == outcome.before)
          }
        }
      }

      @Test(
        "State survives the instantiation of every one of 10,000 rows",
        arguments: StateContainer.allCases
      )
      func everyRowInstantiated(container: StateContainer) {
        let outcome = measureRowState(container: container, away: .throughEveryRow)
        // Observed on macOS 27.2.1: scrolling a page at a time made all 10,000
        // rows appear.
        #expect(outcome.distinctRowsAppeared == 10_000)
        expectKept(outcome)
        // Observed on macOS 27.2.1: row 3's `onDisappear` ran while it was away,
        // and its `onAppear` ran again on the return and saw the kept state.
        #expect(outcome.disappearedWhileAway)
        #expect(outcome.appearReadOnReturn == outcome.before)
        // Observed on macOS 27.2.1: all 10,000 rows got a state of their own,
        // and at the end none of the 10,000 states has been destroyed. SwiftUI
        // holds the state of every row that it ever instantiated.
        #expect(outcome.rowsWithState == 10_000)
        #expect(outcome.rowStatesDestroyed == 0)
      }

      @Test(
        "State is kept when the row reads nothing observable",
        arguments: StateContainer.allCases
      )
      func withoutEpoch(container: StateContainer) {
        // The other tests force a body evaluation through an `@Observable`
        // epoch. This one has no such dependency: it reads the state in the
        // `onAppear` that runs when the row comes back.
        let outcome = measureRowState(
          container: container, away: .jump(3000), observesEpoch: false)
        // Observed on macOS 27.2.1: kept, as with the epoch.
        #expect(outcome.before?.count == 42)
        #expect(!outcome.stateDestroyedWhileAway)
        #expect(outcome.disappearedWhileAway)
        #expect(!outcome.bodyRanAgainOnReturn)
        #expect(outcome.appearReadOnReturn == outcome.before)
      }
    }

    // MARK: - Experiment 6

    /// Experiment 6. A LazyVStack has no prefetch margin: it instantiates
    /// exactly the rows that come into view. A List sizes its first batch from
    /// an estimated row height, so at rest it also holds rows below the window
    /// (2 in a 300-point window). After that, a row appears as it comes into
    /// view on the way forward, and 27 points before that on the way back.
    @MainActor
    @Suite("6. onAppear and onDisappear timing, and the prefetch margin")
    struct AppearDisappear {
      private func makeLazyStack(_ recorder: ProbeRecorder) -> ProbeWindow<some View> {
        ProbeWindow(size: CGSize(width: 400, height: 300)) {
          ScrollView {
            LazyVStack(spacing: 0) {
              ForEach(0..<1000, id: \.self) { index in
                ProbeRow(index, recorder: recorder)
              }
            }
          }
        }
      }

      private func makeList(
        _ recorder: ProbeRecorder, height: CGFloat = 300
      ) -> ProbeWindow<some View> {
        ProbeWindow(size: CGSize(width: 400, height: height)) {
          List(ProbeItem.make(1000)) { item in
            ProbeRow(item.id, recorder: recorder)
          }
        }
      }

      private func report(_ label: String, _ steps: [ScrollStep]) {
        for step in steps {
          ReferenceExperiments.report("exp6", "\(label): \(step)")
        }
      }

      @Test("LazyVStack in a ScrollView: one point at a time")
      func lazyVStackStepByStep() {
        let recorder = ProbeRecorder()
        let probe = makeLazyStack(recorder)
        defer { probe.close() }
        probe.settle { recorder.counts }
        ReferenceExperiments.report(
          "exp6", "LazyVStack at rest: live=\(recorder.liveRows.sorted()) \(recorder.counts)")
        // Observed on macOS 27.2.1: at rest exactly the 15 visible rows have
        // appeared, and exactly 15 row bodies have run. No row beyond the
        // visible ones: the prefetch margin is 0 rows.
        #expect(recorder.liveRows == Set(0...14))
        #expect(recorder.counts.bodies == 15)

        let forward = probe.trace(offsets: stride(from: 1, through: 70, by: 1), recorder: recorder)
        report("LazyVStack forward", forward)
        // Observed on macOS 27.2.1: a row appears on the first step that shows
        // one point of it (row 15 starts at 300; at offset 1 the window shows
        // 1..<301). A row disappears on the first step that puts it wholly out
        // of view by one point (row 0 ends at 20; it disappears at offset 21,
        // not at 20, where it only touches the edge).
        #expect(
          forward == [
            ScrollStep(offset: 1, appeared: [15], disappeared: []),
            ScrollStep(offset: 21, appeared: [16], disappeared: [0]),
            ScrollStep(offset: 41, appeared: [17], disappeared: [1]),
            ScrollStep(offset: 61, appeared: [18], disappeared: [2]),
          ])

        let back = probe.trace(offsets: stride(from: 69, through: 0, by: -1), recorder: recorder)
        report("LazyVStack back", back)
        // Observed on macOS 27.2.1: the same rule in the other direction, and
        // `onAppear` runs again for a row that comes back.
        #expect(
          back == [
            ScrollStep(offset: 59, appeared: [2], disappeared: [18]),
            ScrollStep(offset: 39, appeared: [1], disappeared: [17]),
            ScrollStep(offset: 19, appeared: [0], disappeared: [16]),
          ])
        // Observed on macOS 27.2.1: back at offset 0, row 15 only touches the
        // bottom edge and has not disappeared.
        #expect(recorder.liveRows == Set(0...15))

        let jump = probe.trace(offsets: [5000, 0], recorder: recorder, quiet: 0.3)
        report("LazyVStack jump", jump)
        // Observed on macOS 27.2.1: a jump makes every row in view disappear
        // and exactly the 15 rows at the new position appear; the jump back
        // does the reverse.
        #expect(
          jump == [
            ScrollStep(offset: 5000, appeared: Array(250...264), disappeared: Array(0...15)),
            ScrollStep(offset: 0, appeared: Array(0...14), disappeared: Array(250...264)),
          ])
        // Observed on macOS 27.2.1: row 0 appeared three times (start, step
        // back, jump back) and disappeared twice.
        #expect(recorder.appears.filter { $0 == 0 }.count == 3)
        #expect(recorder.disappears.filter { $0 == 0 }.count == 2)
        // Observed on macOS 27.2.1: only the rows that were in view ever ran a
        // body (rows 0...18 and 250...264), once each.
        #expect(recorder.counts.bodies == 34)
        #expect(recorder.counts.distinctBodies == 34)
      }

      @Test("LazyVStack in a ScrollView: scroll-wheel events")
      func lazyVStackScrollWheel() {
        let recorder = ProbeRecorder()
        let probe = makeLazyStack(recorder)
        defer { probe.close() }
        probe.settle { recorder.counts }
        let center = probe.center(of: probe.host)
        let forward = probe.trace(offsets: stride(from: 1, through: 70, by: 1), recorder: recorder)
        { _ in
          probe.scrollWheel(deltaY: 1, at: center)
        }
        report("LazyVStack wheel", forward)
        ReferenceExperiments.report("exp6", "LazyVStack wheel: final offset \(probe.scrollOffset)")
        // Observed on macOS 27.2.1: 70 one-point scroll-wheel events move the
        // content 70 points and give the same steps as moving the clip view.
        #expect(probe.scrollOffset == 70)
        #expect(
          forward == [
            ScrollStep(offset: 1, appeared: [15], disappeared: []),
            ScrollStep(offset: 21, appeared: [16], disappeared: [0]),
            ScrollStep(offset: 41, appeared: [17], disappeared: [1]),
            ScrollStep(offset: 61, appeared: [18], disappeared: [2]),
          ])
      }

      @Test("List: one point at a time")
      func listStepByStep() throws {
        let recorder = ProbeRecorder()
        let probe = makeList(recorder)
        defer { probe.close() }
        probe.settle { recorder.counts }
        let table = try #require(probe.descendants(of: NSTableView.self).first)
        ReferenceExperiments.report(
          "exp6",
          "List at rest: live=\(recorder.liveRows.sorted()) \(recorder.counts) "
            + "row0=\(table.rect(ofRow: 0)) row12=\(table.rect(ofRow: 12)) "
            + "estimatedRowHeight=\(table.rowHeight) documentHeight=\(table.frame.height)"
        )
        // Observed on macOS 27.2.1: a measured row is 28 points high and the
        // first row starts at 10.
        #expect(table.rect(ofRow: 0) == CGRect(x: 0, y: 10, width: 385, height: 28))
        // Observed on macOS 27.2.1: at rest rows 0...12 have appeared. Rows
        // 0...10 are in view; rows 11 and 12 (318..<374) are below the window.
        #expect(recorder.liveRows == Set(0...12))
        #expect(recorder.counts.bodies == 13)

        let forward = probe.trace(offsets: stride(from: 1, through: 130, by: 1), recorder: recorder)
        report("List forward", forward)
        // Observed on macOS 27.2.1: nothing happens until row 13 (374..<402)
        // comes into view by one point at offset 75. Rows 11 and 12 were
        // already there. Then one row appears as each row comes into view, and
        // the oldest row disappears in the same step: row 0 (10..<38) went out
        // of view at offset 38 and disappears at 75, 37 points later.
        #expect(
          forward == [
            ScrollStep(offset: 75, appeared: [13], disappeared: [0]),
            ScrollStep(offset: 103, appeared: [14], disappeared: [1]),
          ])
        // Observed on macOS 27.2.1: the list holds 13 rows. Rows 2 and 3 are
        // above the visible area (130..<430) and have not disappeared.
        #expect(recorder.liveRows == Set(2...14))

        let back = probe.trace(offsets: stride(from: 129, through: 0, by: -1), recorder: recorder)
        report("List back", back)
        // Observed on macOS 27.2.1: on the way back row 1 (38..<66) appears at
        // offset 93, 27 points before it comes into view, and row 14
        // (402..<430), out of view since offset 101, disappears in that step.
        #expect(
          back == [
            ScrollStep(offset: 93, appeared: [1], disappeared: [14]),
            ScrollStep(offset: 65, appeared: [0], disappeared: [13]),
          ])
        // Observed on macOS 27.2.1: back at offset 0 the same 13 rows are live
        // as at rest.
        #expect(recorder.liveRows == Set(0...12))

        let jump = probe.trace(offsets: [5000], recorder: recorder, quiet: 0.3)
        report("List jump", jump)
        ReferenceExperiments.report("exp6", "List jump: settled at offset \(probe.scrollOffset)")
        // Observed on macOS 27.2.1: a jump to offset 5,000 shows rows 204...217.
        // With 28-point rows it would show rows 178...189: the list places rows
        // that it has not measured by the estimated height. The content lands
        // at 5,004, not 5,000: the list moves it by 4 points as it measures the
        // new rows.
        #expect(
          jump == [
            ScrollStep(offset: 5004, appeared: Array(204...217), disappeared: Array(0...12))
          ])

        let jumpBack = probe.trace(offsets: [0], recorder: recorder, quiet: 0.3)
        report("List jump back", jumpBack)
        // Observed on macOS 27.2.1: after the jump back only rows 0...10, the
        // rows in view, have appeared: 11 rows, not the 13 of the first layout.
        #expect(
          jumpBack == [
            ScrollStep(offset: 0, appeared: Array(0...10), disappeared: Array(204...217))
          ])
        #expect(recorder.liveRows == Set(0...10))
        // Observed on macOS 27.2.1: row 0 appeared three times and disappeared
        // twice.
        #expect(recorder.appears.filter { $0 == 0 }.count == 3)
        #expect(recorder.disappears.filter { $0 == 0 }.count == 2)
        // Observed on macOS 27.2.1: 29 row bodies ran, for rows 0...14 and
        // 204...217, once each.
        #expect(recorder.counts.bodies == 29)
        #expect(recorder.counts.distinctBodies == 29)
      }

      @Test("List: the first batch follows the estimated row height", arguments: [240, 300, 500])
      func listFirstBatch(height: Int) throws {
        let recorder = ProbeRecorder()
        let probe = makeList(recorder, height: CGFloat(height))
        defer { probe.close() }
        probe.settle { recorder.counts }
        let table = try #require(probe.descendants(of: NSTableView.self).first)
        let visible = table.rows(in: table.visibleRect)
        ReferenceExperiments.report(
          "exp6",
          "List \(height) points high: appeared=\(recorder.liveRows.sorted().count) rows, "
            + "in view=\(visible.length) rows, estimatedRowHeight=\(table.rowHeight)"
        )
        // Observed on macOS 27.2.1: the table's row height before measurement
        // is 24 points.
        #expect(table.rowHeight == 24)
        // Observed on macOS 27.2.1: 10, 13 and 21 rows appear for heights of
        // 240, 300 and 500 points. That is the height divided by 24, rounded
        // up; the rows in view (28 points each) are 9, 11 and 18.
        let expected = [240: 10, 300: 13, 500: 21]
        let inView = [240: 9, 300: 11, 500: 18]
        #expect(recorder.liveRows.count == expected[height])
        #expect(recorder.counts.bodies == expected[height])
        #expect(visible.length == inView[height])
      }

      @Test("Callbacks run with the scroll, not later")
      func callbackTiming() {
        do {
          let recorder = ProbeRecorder()
          let probe = makeLazyStack(recorder)
          defer { probe.close() }
          probe.settle { recorder.counts }
          let appearsBefore = recorder.appears.count
          let disappearsBefore = recorder.disappears.count
          probe.scroll(to: 2000)
          let appearedInCall = recorder.appears.count - appearsBefore
          let disappearedInCall = recorder.disappears.count - disappearsBefore
          probe.settle { recorder.counts }
          ReferenceExperiments.report(
            "exp6",
            "LazyVStack timing: inside the scroll call appeared=\(appearedInCall) "
              + "disappeared=\(disappearedInCall); after settling "
              + "appeared=\(recorder.appears.count - appearsBefore) "
              + "disappeared=\(recorder.disappears.count - disappearsBefore)"
          )
          // Observed on macOS 27.2.1: all 15 `onDisappear` and all 15 `onAppear`
          // calls run before the call that moves the clip view returns.
          #expect(appearedInCall == 15)
          #expect(disappearedInCall == 15)
          #expect(recorder.appears.count - appearsBefore == 15)
          #expect(recorder.disappears.count - disappearsBefore == 15)
        }
        do {
          let recorder = ProbeRecorder()
          let probe = makeList(recorder)
          defer { probe.close() }
          probe.settle { recorder.counts }
          let appearsBefore = recorder.appears.count
          let disappearsBefore = recorder.disappears.count
          probe.scroll(to: 2000)
          let appearedInCall = recorder.appears.count - appearsBefore
          let disappearedInCall = recorder.disappears.count - disappearsBefore
          var steps = 0
          while recorder.appears.count == appearsBefore && steps < 200 {
            probe.step(0.001)
            steps += 1
          }
          probe.settle { recorder.counts }
          ReferenceExperiments.report(
            "exp6",
            "List timing: inside the scroll call appeared=\(appearedInCall) "
              + "disappeared=\(disappearedInCall); first onAppear after \(steps) event-loop "
              + "step(s); after settling appeared=\(recorder.appears.count - appearsBefore) "
              + "disappeared=\(recorder.disappears.count - disappearsBefore)"
          )
          // Observed on macOS 27.2.1: all 13 `onDisappear` calls run before the
          // call that moves the clip view returns. No `onAppear` runs inside
          // that call; the `onAppear` calls run on the next turn of the event
          // loop.
          #expect(disappearedInCall == 13)
          #expect(appearedInCall == 0)
          #expect(steps == 1)
          #expect(recorder.disappears.count - disappearsBefore == 13)
        }
      }
    }
  }
#endif
