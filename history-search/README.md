# Shell history search

Search saved commands without leaving the normal terminal screen. The
[app](Sources/HistorySearch/HistorySearch.swift) requests eight rows with
`.terminalPlacement(.bottom(rows: 8))` on its primary `WindowGroup`.
It uses the terminal-only `SwiftTUICLI` runner on macOS and Linux.

## Try it

From the examples repository, use sample commands first. This works
without a history file.

```sh
swiftly run swift run --package-path history-search history-search --demo
```

Type `gst` to find `git status --short` and `git stash list`. The letters
can be separated, but they must occur in order. Matching letters are
underlined. Adjacent letters, word starts and command prefixes score
higher. Ties favor the most recent command.

| Key | Action |
| --- | --- |
| Type or paste | Filter the list and move to the best match |
| ↑ / ↓ | Move through results without leaving the search field |
| Enter | Close the picker and print the selected command |
| Esc or Ctrl-C | Cancel without printing a command |

The picker never executes a command or writes to history. It displays
fewer matches in a short terminal. If only the input fits, Enter waits
until a result is visible. The count and key hints stay short so the line
above the caret is less likely to wrap during a resize. The picker hides
the hints first on a narrow terminal. A resize can leave a previous frame
on screen or in scrollback. Avoid histories that contain secrets. Use
`--demo` when sharing a screen.

For a prompt that starts where the shell left off, see
[inline-confirm](../inline-confirm/README.md).

## Search your history

```sh
swiftly run swift build -c release --package-path history-search
picker="$PWD/history-search/.build/release/history-search"
"$picker"
"$picker" --file "$HOME/.bash_history"
```

An explicit `--file PATH` takes precedence over an exported `HISTFILE`.
Otherwise the app uses `~/.zsh_history` for Zsh and `~/.bash_history`
for other shells. Only commands already saved to disk are available.
If your shell keeps `HISTFILE` private, use `"$picker" --file "$HISTFILE"`.

The [reader](Sources/HistorySearch/History.swift) uses the latest 4 MiB
of a regular file. It reads one command per line, strips Zsh extended
history prefixes, skips Bash timestamp lines and keeps the newest copy
of each command. It skips backslash-continued entries, blank lines,
invalid UTF-8, terminal control characters and lines over 8 KiB. It
doesn't reconstruct multiline commands from separate physical lines.

## Put the selection on the command line

With `--widget`, the picker draws on the terminal connected to stderr.
Only the selected command goes to stdout. Cancellation returns status 1
and leaves the shell buffer alone. Review the command before pressing
Enter in your shell.

For a temporary Zsh binding, set `picker` as above and run this in the
same interactive shell. Ctrl-R opens the picker.

```zsh
pick-history() {
  local chosen
  zle -I
  chosen=$(HISTFILE="$HISTFILE" "$picker" --widget </dev/tty) || return
  BUFFER=$chosen
  CURSOR=${#BUFFER}
}
zle -N pick-history
bindkey '^R' pick-history
```

Use this Readline binding with Bash 4 or later. The Bash 3.2 shipped
with macOS lacks the Readline variables the widget uses.

```bash
pick_history() {
  local chosen
  chosen=$(HISTFILE="$HISTFILE" "$picker" --widget </dev/tty) || return
  READLINE_LINE=$chosen
  READLINE_POINT=${#READLINE_LINE}
}
bind -x '"\C-r":pick_history'
```

## Test

```sh
swiftly run swift test --package-path history-search
```

Tests use generated commands and temporary files. The
[picker](Sources/HistorySearch/HistoryPicker.swift) uses the framework's
text field for editing. Only result navigation handles the arrow keys.
The [search model](Sources/HistorySearch/Search.swift) ranks commands on
query edits and computes highlights only for the visible results.
