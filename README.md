# SwiftTUI Examples

**SwiftUI semantics, drawn in terminal cells**, and the same authored `App`
shipped to every host. This repo holds runnable examples for
[`SwiftTUI`](https://github.com/SwiftTUI/swift-tui): one directory per demo, each
proving a specific capability, each with the exact command to run it.

![Status](https://img.shields.io/badge/status-0.22.0%20pre--release-DAA520)

## Start here

Pick by what you want to see, then run one command:

- **The most in one window**: run [`gallery`](gallery) for tabs, controls,
  charts, images, animated GIFs, popovers, and physics in a single terminal app.
- **One source on every host**: clone the `1.0.0-alpha.11` tag of
  [the counter demo](https://github.com/SwiftTUI/swift-tui-counter-demo/tree/1.0.0-alpha.11)
  to run the same `CounterView` in a terminal or the browser.
- **The smallest possible start**: read [`minimal`](minimal), one
  `RenderOnce.print(...)` with no app runtime and no argument parser.
- Try [text-editor](text-editor) for wrapping, search and spelling or
  [composer](composer) for keyboard shortcuts, toolbar actions and draft recall.
- Try [inline-confirm](inline-confirm) for a three-row confirmation at the shell cursor.
- Try [history-search](history-search) to search saved shell commands by
  typing a few letters into the bottom eight rows. Use `--demo` to try it with sample commands.
- **A polished document reader**: run [`mrkdwn`](mrkdwn) for complete GFM
  compilation, responsive navigation, XDG theming, and bounded images.
- **A terminal data workbench**: run [`csvui`](csvui) for lazy CSV/TSV viewing,
  sparse editing, projections, live reload, and conflict-aware atomic saves.

Building something specific? Scan the [roster](#roster) by what each example
proves, or jump straight to a package in [By product](#by-product).

## Prerequisites

- **Swift 6.4.x** (`.swift-version` pins 6.4.3).
- Commands below use **[`swiftly`](https://www.swift.org/swiftly/)** so every example builds
  against the repository pinned toolchain. If Swift 6.4.x is active through
  Xcode 27 or `PATH`, remove the `swiftly run` prefix. Then run the bare
  `swift ...` command.
- **macOS 15 or later** for the Apple SwiftUI layout reference.

Run from the repo root unless a local README says otherwise.

## Quick start

```bash
git clone https://github.com/SwiftTUI/swift-tui-examples.git
cd swift-tui-examples
swiftly run swift run --package-path gallery gallery-demo   # the full workbench
swiftly run swift run --package-path minimal minimal        # the smallest path
```

The Swift packages select `1.0.0-alpha.12` for Core and `1.0.0-alpha.11` for the other SwiftTUI packages. Keep the exact
pins when adapting an example. APIs may change between alphas. The committed
locks select the tested revisions. No other checkout is needed. Third-party
dependencies such as `swift-markdown` retain their release requirements.

## Roster

| Example | Host | What it proves | Run |
| --- | --- | --- | --- |
| [minimal](minimal) | CLI | Smallest `RenderOnce.print(...)` path for report-like CLI output, with no app runtime or argument parser | `swiftly run swift run --package-path minimal minimal` |
| [hot-reload](hot-reload) | Terminal | Codable integer/reference counter with a guarded compiled-reload export and lifecycle probe | `swiftly run swift run --package-path hot-reload HotReloadDemo` |
| [equatable-demo](equatable-demo) | Terminal | Smallest `View.equatable()` usage: a stable panel is memoized (reused across frames) while a counter updates | `swiftly run swift run --package-path equatable-demo EquatableDemo` |
| [text-editor](text-editor) | Terminal+Web | Plain text editing with word wrap, search, spelling, undo, a searchable Edit menu and shortcut hints from the active editor | `swiftly run swift run --package-path text-editor text-editor` |
| [composer](composer) | Terminal+Web | Styled multiline message composer with custom submit shortcuts, keyboard-accessible actions and draft recall | `swiftly run swift run --package-path composer composer` |
| [inline-confirm](inline-confirm) | Terminal | Three-row confirmation at the insertion point with Escape to cancel | `swiftly run swift run --package-path inline-confirm inline-confirm` |
| [history-search](history-search) | Terminal | Fuzzy shell history search in a bottom-aligned `WindowGroup` with keyboard selection and optional shell bindings | `swiftly run swift run --package-path history-search history-search --demo` |
| [argparse](argparse) | Terminal | `SwiftTUICommand` conformance, consumer flags, standard SwiftTUI flags, and completions in one app type | `swiftly run swift run --package-path argparse argparse-demo --help` |
| [gallery](gallery) | Terminal+Web | Primary component workbench: tabs, controls, the style system (all 28 open style families, built-ins beside custom conformances), palette, text input, scroll commands, charts, images, animated GIFs, file drop, popovers, and logo-breaker physics | `swiftly run swift run --package-path gallery gallery-demo` |
| [layouts](layouts) | Terminal | SwiftTUI layout catalog with behavior tests for stacks, frames, geometry, scrolling, overlays, shapes, matched geometry, and custom layouts | `swiftly run swift run --package-path layouts layouts-demo` |
| [LayoutsSwiftUI](LayoutsSwiftUI) | Native SwiftUI | Apple SwiftUI reference layouts with matching IDs for comparison with [layouts](layouts) | `swiftly run swift run --package-path LayoutsSwiftUI layouts-swiftui-demo` |
| [sextant](sextant) | Terminal | Miller-column browser and file previews through `SwiftTUITerminalView` / `TerminalProcessSession` | `swiftly run swift run --package-path sextant sextant` |
| [terminal-workspace](terminal-workspace) | Terminal | Terminal multiplexer built on `SwiftTUITerminalView`, with an example-owned workspace layer: tabs, splits, retained sessions, command-palette actions, and persisted layout metadata | `swiftly run swift run --package-path terminal-workspace terminal-workspace` |
| [mrkdwn](mrkdwn) | Terminal | Responsive CommonMark/GFM reader with outline, search, local-document history, XDG TOML themes, and bounded images | `swiftly run swift run --package-path mrkdwn mrkdwn README.md` |
| [csvui](csvui) | Terminal | Viewer-first CSV/TSV workbench with lazy row decoding, sparse edits, search/filter/sort projections, XDG theming, live reload, and safe atomic saves | `swiftly run swift run --package-path csvui csvui data.csv` |
| [git-viz](git-viz) | CLI | `SwiftTUICharts` over real git data, with a command for every chart primitive | `swiftly run swift run --package-path git-viz git-viz dashboard --path .` |
| [gifcat](gifcat) | Terminal | `SwiftTUIAnimatedImage` playback, source GIF delays, regular-size image attachments, and row-major tiling of multiple GIFs | `swiftly run swift run --package-path gifcat gifcat gifeditor/nyan.gif` |
| [gifeditor](gifeditor) | Terminal+Web | Full GIF editor: half-cell canvas, palette, tools, layers, timeline, pointer input, undo/redo, and GIF import/export | `swiftly run swift run --package-path gifeditor gifeditor` |
| [preview-readiness](preview-readiness) | Terminal | Real terminal input, tab state, animation completions and image opacity | `swiftly run swift run --package-path preview-readiness preview-readiness-terminal` |
| [swift-tui-counter-demo](https://github.com/SwiftTUI/swift-tui-counter-demo) | Terminal+Web | One shared `CounterView` runs in the terminal and ships as a static WASI browser bundle (the swifttui.sh live demo) | `git clone -b 1.0.0-alpha.11 https://github.com/SwiftTUI/swift-tui-counter-demo.git` |
| [WebHostExample](WebHostExample) | Terminal+Web | Smallest `SwiftTUI` convenience app: terminal by default, localhost browser host with `--web` | `swiftly run swift run --package-path WebHostExample WebHostExample --web` |

## By product

Already know the package you need? Jump straight to an example that uses it.

| Product or package | Examples |
| --- | --- |
| `SwiftTUI` convenience surface | [text-editor](text-editor), [composer](composer), [argparse](argparse), [gallery](gallery), [layouts](layouts), [sextant](sextant), [terminal-workspace](terminal-workspace), [mrkdwn](mrkdwn), [csvui](csvui), [gifcat](gifcat), [gifeditor](gifeditor), [WebHostExample](WebHostExample) |
| `SwiftTUIRuntime` / host-managed scenes | [gallery](gallery), [preview-readiness](preview-readiness), [swift-tui-counter-demo](https://github.com/SwiftTUI/swift-tui-counter-demo) |
| `SwiftTUICLI` / one-shot rendering and terminal launch | [minimal](minimal), [inline-confirm](inline-confirm), [history-search](history-search), [git-viz](git-viz), [preview-readiness](preview-readiness) |
| `SwiftTUIArguments` / `SwiftTUICommand` | [argparse](argparse), [gallery](gallery), [gifeditor](gifeditor), [git-viz](git-viz) |
| `SwiftTUICharts` (separate [`swift-tui-charts`](https://github.com/SwiftTUI/swift-tui-charts) package) | [git-viz](git-viz), [gallery](gallery), [layouts](layouts) |
| `SwiftTUIAnimatedImage` | Included by `SwiftTUI`. Used directly by [gifcat](gifcat) and [gallery](gallery) |
| `SwiftTUITerminalView` | [sextant](sextant), [terminal-workspace](terminal-workspace) |
| `SwiftTUIWebHostCLI` | Included by `SwiftTUI`. Used directly by [gifeditor](gifeditor) |
| `SwiftTUIWASI`, `@swifttui/web`, `@swifttui/build` | [swift-tui-counter-demo](https://github.com/SwiftTUI/swift-tui-counter-demo) (own repo, the swifttui.sh live demo) |

The [coverage document](docs/EXAMPLE-COVERAGE.md) contains the full matrix,
category definitions, gate contract, and new-example checklist. Read the
[DocC reference](https://swifttui.sh/docs/documentation/) for the APIs behind
these demos. The browser packages live in
[`swift-tui-web`](https://github.com/SwiftTUI/swift-tui-web).

## Tests

Run checks locally with the pinned toolchain. The CI schedules below apply to `main`.

- **Framework seam** (`bun run check:linux`, every push and pull request):
  builds the Linux-compatible packages in debug and runs the suites that
  exercise SwiftTUI behaviour — WebHostExample, mrkdwn's view/model/journey suites, csvui's
  view-contract and journey suites, gallery, gifcat, text-editor, composer and history-search. Every step runs under a
  silence watchdog (`Scripts/lib/step_watchdog.sh`), so a hang is killed with
  a thread dump after minutes instead of running to the job cap.
- **App logic** (`bun run check:focused`, or `--package <name>` for one):
  gifeditor, sextant, git-viz, terminal-workspace, history-search and the mrkdwn/csvui
  domain suites. These test the apps rather than the framework, so they run
  when their package changes, on dispatch, and on release tags.
- **Framework HEAD seam** (`.github/workflows/framework-head.yml`, every six
  hours, skipped when nothing landed): the framework-seam lane against the
  current sibling sources. The script selects `main` for Core, the launcher,
  Charts, Effects and Terminal View.
  `Scripts/localize_siblings.sh` clones the siblings, copies this repository
  into a throwaway directory, rewrites the copy's manifests to local paths,
  and runs the gate there. Committed manifests stay unchanged.

To test one example, run `swiftly run swift test --package-path <example>`.
Run `Scripts/preview_readiness_terminal_journey.sh` for the opt-in terminal
journey. On macOS, `bun run check:macos` also builds the Apple SwiftUI
reference and checks that the two layout catalogs match.

Release-configuration builds (`bun run check:release`) run on tags and explicit
release-build dispatches. The macOS lane also runs on main pushes. To validate
the complete release build before tagging:

```sh
gh workflow run test.yml --ref <candidate-branch> -f run_macos=true -f release_builds=true
```

The gate groups debug builds before release builds so Swift Build can reuse
the shared framework's optimized products across examples. See the
[coverage document](docs/EXAMPLE-COVERAGE.md) for the `check:linux`,
`check:macos`, and `check` build gates and their scratch-directory
environment variables, and [`AGENTS.md`](AGENTS.md) for the toolchain policy.

## License

MIT. See [LICENSE](LICENSE).

## Version compatibility

See the [compatibility policy](docs/COMPATIBILITY.md) for supported releases.
Development lock files record the tested commits. Test/inspection tooling that imports unratified
SPI or private engine APIs remains experimental. Run its tests when
updating locks. Application views use supported authoring APIs.
