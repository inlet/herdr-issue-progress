#!/usr/bin/env bash
# Runs every test in tests/. Seconds, no network: the `gh`, `hc` and `herdr-app` these tests talk
# to are stubs (tests/lib.sh), so nothing here reads or writes the tracker or touches Herdr.
#
# A file whose subject this machine cannot run does not run: it says why, and the last line names
# every one of them, so nothing is skipped quietly. A file that can run only in part runs the rest,
# and the last line names it among the files that ran in part. The progress pane's does that off a
# Mac for the part that runs the pane in a terminal script(1) makes, whose flags it writes as a
# Mac's script(1) takes them.
#
#   tests/run.sh              every test
#   tests/run.sh <name>       the ones whose filename contains <name>
set -u

cd "$(dirname "$0")" || exit 1

match="${1:-}"
failed=0
ran=0
not_run=""
# Where a file that stands down in part writes its name (tests/lib.sh, stands_down_in_part).
in_part=$(mktemp "${TMPDIR:-/tmp}/issue-progress-tests.XXXXXX") || exit 1
trap 'rm -f "$in_part"' EXIT
export TOOL_TESTS_IN_PART=$in_part

for t in ./*-test.sh; do
  [ -f "$t" ] || continue
  case "$t" in *"$match"*) ;; *) continue ;; esac
  bash "$t"
  case $? in
  0) ran=$((ran + 1)) ;;
  3) not_run="${not_run:+$not_run, }${t#./}" ;; # it said what it needs and ran nothing
  *)
    ran=$((ran + 1))
    failed=$((failed + 1))
    ;;
  esac
done

if [ "$ran" = "0" ]; then
  if [ -n "$not_run" ]; then
    echo "no test file ran: $not_run" # files matched and every one stood down, which is not a pass
    exit 1
  fi
  echo "no test matched '$match'"
  exit 0
fi

ran_in_part=$(sort -u "$in_part" | paste -sd , - | sed 's/,/, /g')
not_all=${ran_in_part:+, and these ran in part: $ran_in_part}${not_run:+, and these did not run: $not_run}
if [ "$failed" = "0" ]; then
  echo "all $ran test files passed$not_all"
  exit 0
fi

echo "$failed of $ran test files failed$not_all"
exit 1
