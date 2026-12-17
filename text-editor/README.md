# Field Notes

A plain `TextEditor` wraps a short notebook entry. Find, Undo, Spelling and
the searchable Edit menu all act on the same selection, including after Tab
moves focus to the toolbar. The first frame tells you how to reach **Edit**.
Once the editor knows the input source, it shows the shortcuts reported by
`TextEditorActions.shortcuts(for:)` for that keyboard.

From the examples repository, run the terminal app or its public API tests.

```sh
swiftly run swift run --package-path text-editor text-editor
swiftly run swift test --package-path text-editor --no-parallel
```

Add `--web` to serve the app on localhost. Follow the printed link or add
`--web --open` to launch a browser. All changes stay in memory.

## Try it with the keyboard

1. Type in the notes and use Home and End on a wrapped line. In a browser
   with Apple shortcuts, use Command+Left and Command+Right. Resize the window
   and watch the selection count and active end. Each combined accent or
   joined emoji counts as one Swift character.
2. Tab to **Find**, press Return, enter `heron` and accept. Type `crane` to
   replace the matching word. Tab to **Undo** and activate it to restore the
   bird's name.
3. In the terminal preset, press Ctrl+A to reach the start of a row.
   Use Ctrl+G or F4 each time you open **Edit**. Choose `Start Selection`,
   press Ctrl+E, choose `Copy Within App`, then `Finish Selection`. Move to
   the end of the document and choose `Paste Within App`. This works without
   a system clipboard or a Shift modifier. On a Windows console or in a
   browser, use Shift+F10 and choose `Row Start` and `Row End` in place of
   Ctrl+A and Ctrl+E. If you Tab to **Edit**, focus leaves the notes,
   ending selection mode and keeping the range. Skip `Finish Selection`.
4. Choose **Spelling** and use Edit to find the next misspelling. The sample
   contains `teh` so there is a correction to try. Escape dismisses a menu.
5. Tab to **Classic Ctrl+A** and press Return. When the checkmark appears,
   Tab past **Quit** to return to the notes. Ctrl+A now selects the entire
   document. Clear the checkbox to restore the automatic keymap. Tab to
   **Quit** and press Return to exit.

When scripting that last step, wait for the checked frame before sending
the two Tabs and Ctrl+A. Keys sent in the same batch as the toggle can
still use the previously displayed keymap.

For a linear screen-reader session, append `--reader`. Enter `category Controls`
to reach **Field notes**, enter `edit`, then try `read`, `select 0 3`, `insert High` and
`commands`. Use `do undo` to reverse the insertion. `save` commits the
draft to this app. `cancel` leaves the previous text in place.

## What to copy

[NotesView](Sources/EditorExample/EditorExample.swift) uses a string binding,
an optional directed selection and an initially automatic editing keymap. A
`TextEditorReader` groups the editor with its buttons. It remembers the
editor across toolbar focus changes and validates its target for each action.
The menu only advertises commands available to the current editor. For a
styled message box and a custom Return binding, see [composer](../composer).

## Terminal forwarding

Start the keyboard inspector before testing a shortcut. It reports decoded
keys and modifiers, without recording the text of an editing session.

```sh
swiftly run swift run --package-path text-editor text-editor --inspect-keyboard
swiftly run swift run --package-path text-editor text-editor --keyboard-reporting classic
```

Actual packets depend on the keyboard and the terminal's configuration.
In these examples `CSI` represents the two bytes `1b 5b`. See the
[Kitty keyboard protocol](https://sw.kovidgoyal.net/kitty/keyboard-protocol/)
for its modifier encoding.

| Input | Expected meaning |
| --- | --- |
| `CSI 1;9D`, `CSI 1;9C` | Command+Left and Command+Right on an enhanced keyboard |
| `CSI 1;10C` | Shift+Command+Right |
| `CSI 1;13D` | Control+Command+Left |
| `CSI 13;9u`, `CSI 13;2u` | Command+Return and Shift+Return |
| `CSI 1;5D`, `1b 62` | Ctrl+Left and Alt+B in classic input |
| Hex `01`, `05` | Ctrl+A and Ctrl+E, the terminal row-edge shortcuts |
| Hex `09`, `0d` | Tab and Return, even when another chord produced the same bytes |

On macOS, [Ghostty's default key bindings](https://github.com/ghostty-org/ghostty/blob/main/src/config/Config.zig#L7010-L7039)
may translate Command+Left and Command+Right to Ctrl+A and Ctrl+E. Keep the
defaults for classic input. To test distinct Command chords in an enhanced
session, add these [Ghostty overrides](https://ghostty.org/docs/config/keybind/reference#unbind)
to a profile and reload it.

```ini
keybind = cmd+arrow_left=unbind
keybind = cmd+arrow_right=unbind
```

Check that the inspector sees Command with each arrow. If the chord is lost,
remove the overrides and use **Edit**. In Kitty,
[`macos_option_as_alt left`](https://sw.kovidgoyal.net/kitty/conf/#opt-kitty.macos_option_as_alt)
lets the left Option key act as Alt while the right one remains available for
accented text. A terminal, browser or multiplexer may still intercept keys.
For example, [macOS uses Command+Tab and Command+Space](https://support.apple.com/en-us/102650)
for app switching and Spotlight. Protocol negotiation cannot recover a key
the operating system consumes.

The terminal preset uses Ctrl+A for row start. Use Alt+A or Edit → Select
All for the entire document. An app that needs the older Ctrl+A behavior
can apply `.textEditingKeymap(.classic)`, as the checkbox does here.
With [GNU Screen's default bindings](https://www.gnu.org/software/screen/manual/screen.pdf#page=21),
press Ctrl+A followed by a plain `a` to send Ctrl+A to the app. The
keyboard-reporting flag controls transport independently.
