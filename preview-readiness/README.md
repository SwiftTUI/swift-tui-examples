# Terminal preview readiness

This example exercises text editing, pointer input, tab state, animation
completion and image opacity through a running SwiftTUI terminal app.

From the examples repository root, run the app interactively with Swift 6.4.

```bash
swiftly run swift run --package-path preview-readiness preview-readiness-terminal
```

Use the following command to drive the executable through a pseudoterminal
and verify the output, including the pixels in the Kitty image transfer.

```bash
Scripts/preview_readiness_terminal_journey.sh
```

The script builds the executable and enables the opt-in journey test.
Running `swift test` alone skips the journey.
