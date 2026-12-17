# Local Composer

A styled multiline message box shows how to use the stock editor for a chat
composer. **Send** keeps a message in memory for recall. Nothing is sent
over the network or saved to disk.

```sh
swiftly run swift run --package-path composer composer
swiftly run swift test --package-path composer --no-parallel
```

Run from the examples repository. Add `--web` for the localhost browser host
or `--reader` for linear terminal interaction.

## Try it

1. Type `alpha`. Press Shift+Return to insert a newline if your terminal
   distinguishes it. On any keyboard, Tab through **Edit** to **Insert
   Newline** and press Return. The action returns focus to the message.
2. Type `beta`. Press Return, Command+Return or Ctrl+Return to submit, or
   Tab to **Send** and press Return. The status shows a single local
   delivery of 10 characters, including the newline.
3. Type an unfinished message. Press Up at its first displayed row to
   recall the last sent message. Down at the final row restores the
   unfinished draft. Ordinary Up and Down within a message still move
   the caret, including across soft wraps.
4. Tab to **Edit** for keyboard access to search, selection, copy and
   paste. Tab to **Quit** to close the sample.

In a terminal that sends the same byte for Shift+Return and Return, use
**Insert Newline**. Bracketed paste preserves embedded newlines as text.
For unframed terminal paste, choose **Edit → Paste Literally** first,
paste the message and use Ctrl+G to review it. Without a paste boundary
the terminal cannot distinguish a pasted Return from a typed Send. See
[Field Notes](../text-editor#terminal-forwarding) for the keyboard inspector,
byte examples and terminal configuration.

For a screen-reader walkthrough, enter `category Controls` to navigate to
**Message**. Use `edit`, `insert alpha`, `append-line beta`, `read` and
`save`. Enter `find Send` and `activate`, then `find Sent locally` to read
the delivery status. The editor, toolbar actions and status are separate
accessibility elements.

## What to copy

[ComposerView](Sources/ComposerExample/ComposerExample.swift) binds the live
draft directly to `TextEditor`. It maps Return and the two modified Send
chords to `.submit`, then handles delivery in `.onSubmit`. The toolbar
uses the same editor commands through `TextEditorReader`. For a composer
that uses Return for a newline, remove the bare Return override and keep
the modified chords and buttons.

`.onTextEditorBoundary` handles history recall only when a plain vertical
move would leave the editor. The app keeps its own sent-message history
and saves the unsent draft while browsing it. The custom `DraftStyle`
places `configuration.editorContent` exactly once. Padding and a focus
border surround the protected editing surface.
