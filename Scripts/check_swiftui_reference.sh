#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

# Run the check outside the test process. Even _exit(0) bypasses exit hooks.
complete() {
  local expected="$1"
  [[ "$expected" -gt 0 ]] || return 1
  LC_ALL=C grep -Eq "Test run with ${expected} tests in [1-9][0-9]* suites passed([ .]|$)" "$2"
}

if [[ "${1:-}" == --self-test ]]; then
  sample="$(mktemp)"
  trap 'rm -f "$sample"' EXIT
  printf 'Test run with 73 tests in 13 suites passed after 2 seconds.\n' > "$sample"
  complete 73 "$sample"
  if complete 74 "$sample"; then exit 1; fi
  printf 'Test run with 0 tests in 0 suites passed.\n' > "$sample"
  if complete 0 "$sample"; then exit 1; fi
  printf 'Suite "SwiftUI reference experiments" passed.\n' > "$sample"
  if complete 73 "$sample"; then exit 1; fi
  echo "SwiftUI reference completion checks passed"
  exit 0
fi

export SWIFTUI_REFERENCE_EXPERIMENTS=1
package=LayoutsSwiftUI
log="$(mktemp)"
trap 'rm -f "$log"' EXIT
expected="$(swiftly run swift test list --package-path "$package" -j 6 |
  awk '/^LayoutsSwiftUITests[.]SwiftUIReferenceExperiments\// { n++ } END { print n+0 }')"
if [[ "$expected" -eq 0 ]]; then
  echo "No SwiftUI reference experiments discovered." >&2
  exit 1
fi
swiftly run swift test --package-path "$package" --skip-build --no-parallel \
  --filter SwiftUIReferenceExperiments 2>&1 | tee "$log"
if ! complete "$expected" "$log"; then
  echo "Incomplete SwiftUI reference run. Expected a passing summary for $expected tests." >&2
  exit 1
fi
