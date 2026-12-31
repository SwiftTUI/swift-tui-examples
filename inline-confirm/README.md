# Inline confirmation

Run this example in an interactive macOS or Linux terminal.

```sh
swiftly run swift run --package-path inline-confirm inline-confirm
```

Press Return to confirm or Esc or Ctrl-C to cancel. The
[app](Sources/InlineConfirm/InlineConfirm.swift) requests three rows
on the normal screen. It prints `Confirmed` after restoring the terminal.
Cancellation leaves the next prompt on a clean line.

Try it with a few blank lines below the cursor, then near the last row.
The first run can use the space below your command. On a partially written
line the prompt starts one row lower. With too little space the terminal
scrolls. A shorter terminal clamps the layout to its available height.
If the terminal cannot report a reliable position or the screen reflows,
the host reserves fresh rows at the bottom. It never switches to full screen.

Keep the terminal free of other writers until the app returns. Old frames
can remain in scrollback, so avoid sensitive text. To capture a result
through a pipe while drawing on the terminal, see the
[history picker’s widget mode](../history-search/README.md).
