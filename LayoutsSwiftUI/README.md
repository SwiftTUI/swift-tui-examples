# Apple SwiftUI layout reference

This app renders 56 layout examples in Apple SwiftUI. Each example uses the
same catalog ID as its counterpart in [the terminal catalog](../layouts).

## Run

From the examples repository root on macOS 15 or later, run the reference app.

```bash
swiftly run swift run --package-path LayoutsSwiftUI layouts-swiftui-demo
```

Select a layout in the sidebar or use the up and down arrow keys. Drag the
divider below the preview to resize the source code panel.

For a visual comparison, open the matching example in another terminal.

```bash
swiftly run swift run --package-path layouts layouts-demo
```

## Test

```bash
swiftly run swift test --package-path LayoutsSwiftUI --no-parallel
```

`CatalogParityTests` compares the number of entries, IDs, order and markers
across both catalogs. The [terminal tests](../layouts/Tests/LayoutsTests)
cover SwiftTUI rendering and layout behavior.

The package also has reference experiments that measure what Apple's SwiftUI
does with `List`, lazy stacks, keyboard activation and the dismiss action (the
`SwiftUIReference*Experiments.swift` files). They open windows on screen and
take keyboard focus, so they run only on request:

```bash
Scripts/check_swiftui_reference.sh
```

The script discovers the experiments and checks that the test runner reports
that many passing tests. It fails if the process exits without a summary,
even when the process returns zero. A normal exit during the suite also
prints a stack trace and the number of open windows. To check the summary
parser without opening windows, run `Scripts/check_swiftui_reference.sh --self-test`.

The iOS keyboard experiment requires Xcode, XcodeGen and an iOS Simulator
runtime. Its [run script](Tests/iOSKeyboardActivationProbe/run.sh) generates
the test project and creates a temporary simulator.
