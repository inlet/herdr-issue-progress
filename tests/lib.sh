# The harness the tests share. Source it from a *-test.sh file.
#
# A test runs the real script with `gh`, `hc` and `herdr-app` replaced by stubs on the PATH, so
# nothing here can read or write the tracker, Herdr's terminals or its window. A stub records every
# call it gets and hands the call to the case's own `answer` script — a small shell file the test
# writes into `$SBX/case/answer`, which reads the tool name and its arguments and prints what the
# real tool would have. A call the case did not answer exits 1, the way an unreachable tool does.

set -u

TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$TESTS_DIR")"
SBX=""
PASSED=0
FAILED=0
SANDBOXES="$(mktemp -d "${TMPDIR:-/tmp}/issue-progress-tests.XXXXXX")"
trap 'rm -rf "$SANDBOXES"' EXIT  # every case's directory goes when the test file ends

# A file whose subject this machine cannot run says so and stands down, rather than failing every
# case it has for one thing that is not there. The tests run on Linux as well as on the Mac
# (.github/workflows/tests.yml), and run.sh's header says which parts stand down off a Mac and why.
stands_down() {  # $1 = why, in the file's own words. The 3 is run.sh's to read, and is not bash's 2
                 # for a file it could not even parse, which is a failure like any other.
  printf '%s: not run — %s\n' "$(basename "$0")" "$1"
  exit 3
}

stands_down_in_part() {  # $1 = what does not run and why, in the file's own words. The rest of the file
                         # runs, and run.sh's last line names it among the files that ran in part, so a
                         # part is no more skipped quietly than a file is.
  printf '%s: not run in part — %s\n' "$(basename "$0")" "$1"
  [ -z "${TOOL_TESTS_IN_PART:-}" ] || basename "$0" >> "$TOOL_TESTS_IN_PART"
}

sandbox() {  # a fresh case directory and a PATH whose first of each of those tools is the stub
  SBX="$(mktemp -d "$SANDBOXES/case.XXXXXX")"
  mkdir -p "$SBX/bin" "$SBX/case"
  : > "$SBX/calls"
  for tool in gh hc herdr-app; do
    printf '#!/usr/bin/env bash\necho "%s $*" >> "%s/calls"\n[ -x "%s/case/answer" ] || exit 1\nexec "%s/case/answer" %s "$@"\n' \
      "$tool" "$SBX" "$SBX" "$SBX" "$tool" > "$SBX/bin/$tool"
    chmod +x "$SBX/bin/$tool"
  done
}

answer() {  # reads the case's answer script on stdin: a shell body that sees $1 = tool, $2.. = args
  { echo '#!/usr/bin/env bash'; cat; } > "$SBX/case/answer"
  chmod +x "$SBX/case/answer"
}

run() {  # the command under test; its stdout, stderr and exit status are kept for the asserts
  PATH="$SBX/bin:$PATH" "$@" > "$SBX/out" 2> "$SBX/err"
  echo $? > "$SBX/status"
}

out()    { cat "$SBX/out"; }
err()    { cat "$SBX/err"; }
status() { cat "$SBX/status"; }
calls()  { cat "$SBX/calls"; }

assert_eq() {  # $1 = expected, $2 = actual, $3 = what was measured
  if [ "$1" = "$2" ]; then PASSED=$((PASSED + 1)); return; fi
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n  expected: %s\n  actual:   %s\n' "$3" "$1" "$2" >&2
}

done_testing() {
  printf '%s: %d passed, %d failed\n' "$(basename "$0")" "$PASSED" "$FAILED"
  [ "$FAILED" = "0" ]
}
