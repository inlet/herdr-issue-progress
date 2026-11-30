#!/usr/bin/env bash
# issue-progress against a main checkout and two worktrees of it, one linked to issue 7 and one
# linked to nothing, all in the sandbox. `gh`, `hc` and `herdr-app` are the stubs, and the answer
# script reads what a case laid down under `$SBX/case`: what GitHub says of #7 at each read, what
# `hc get` says of the session at each read, which terminals `hc ls` lists, what `herdr-app ls` and
# `status` say. A file of answers is read one line a call and its last line stands from there on, so
# a case can say "live three times, then finished". Herdr's panes are kept in pixels, with a case's
# own pixels a row, so a split halves the session's pane and a resize moves the border below the new
# one, as a drag would. The session's tab is tb1, and the window shows tb1 unless a case says it
# shows another; Herdr in a tab it does not show does what it was seen to do on 2026-11-26: it
# refuses to swap a pane by a direction and to move a border, a focus there takes the window to it,
# and hc's rows for its terminals are not their own. A split gives the new pane its tab's keyboard.
# `sleep` is a stub as well, so a wait is counted rather than waited for, and a case can have
# something happen at its nth second of the pane's loop: the agent naming a criterion, a person
# going to the tab or dragging its border.
. "$(dirname "$0")/lib.sh"
PROGRESS="$ROOT_DIR/bin/issue-progress"

g() { git -c commit.gpgsign=false -c user.email=t@t -c user.name=t "$@"; }

checkout() {  # a main checkout on `main`, a worktree on feat-7 linked to #7, and one on chore-x linked to none
  sandbox
  SBX="$(cd "$SBX" && pwd -P)"  # the paths as git prints them, through any symlink in TMPDIR
  g init -q -b main "$SBX/main"
  g -C "$SBX/main" commit -q --allow-empty -m start
  g -C "$SBX/main" worktree add -q -b feat-7 "$SBX/wt" 2>/dev/null
  g -C "$SBX/main" config branch.feat-7.issue 7
  g -C "$SBX/main" worktree add -q -b chore-x "$SBX/unlinked" 2>/dev/null
  answer <<'EOF'
c="$(cd "$(dirname "$0")" && pwd)"
next() {  # $1 = a file of answers, one a line → the first, taken off unless it is the last
  [ -f "$1" ] || return 1
  sed -n 1p "$1"
  [ "$(wc -l < "$1")" -le 1 ] || { tail -n +2 "$1" > "$1.rest" && mv "$1.rest" "$1"; }
}
flag() {  # $1 = a flag, the rest a call's arguments → the flag's value
  local f=$1; shift
  while [ "$#" -gt 1 ]; do [ "$1" != "$f" ] || { printf '%s' "$2"; return; }; shift; done
}
shown() { cat "$c/shown" 2>/dev/null || echo tb1; }  # the tab the window shows
refused() {  # $1 = what Herdr says when it will not do a thing in a tab it does not show
  echo "herdr-app refused: $1" >> "$c/refusals"
  echo "{\"error\":\"$1\"}"; exit 1
}
terminal() {  # $1 = an address → what hc get says of it: its record from the case, its rows and
              # columns from its pixels when it has a pane here — unless its tab is not shown
  local said rows
  if [ -f "$c/get-$1" ]; then said="$(next "$c/get-$1")"
  elif [ -f "$c/px-$1" ]; then said='{"state":"live","status":null}'
  else said=gone; fi
  [ "$said" != gone ] || { echo '{"error":{"kind":"not_found","message":"no terminal"}}'; exit 3; }
  [ -f "$c/px-$1" ] || { printf '%s\n' "$said"; return; }
  rows=$(( $(cat "$c/px-$1") / $(cat "$c/ppr") ))
  [ "$(shown)" = tb1 ] || [ ! -f "$c/hidden-rows-$1" ] || rows="$(cat "$c/hidden-rows-$1")"
  jq -c --arg a "$1" --argjson r "$rows" --argjson k "$(cat "$c/cols")" '. + {address: $a, rows: $r, cols: $k}' <<< "$said"
}
case "$1 $2" in
  "gh issue")
    [ ! -f "$c/hold" ] || until [ -f "$c/go" ]; do /bin/sleep 0.05; done
    said="$(next "$c/issue-$4")" && [ "$said" != fail ] || exit 1
    printf '%s\n' "$said";;
  "hc get") terminal "$3";;
  "hc ls") cat "$c/ls" 2>/dev/null || echo '{"terminals":[]}';;
  "hc label") ;;
  "herdr-app ls") next "$c/herdr-ls" || exit 1;;
  "herdr-app status")
    jq -cn --arg t "$(shown)" --arg f "$(cat "$c/focus-$(shown)" 2>/dev/null)" \
      '{space: "sp1", tab: $t, focused_pane: $f, font_size: 12, zoom: 1}';;
  "herdr-app do")
    command=$3; shift 3
    case "$command" in
      pane.split)
        [ ! -f "$c/split.fails" ] || { echo '{"error":"no such pane"}'; exit 1; }
        flag --argv "$@" > "$c/split-argv"
        s="$(cat "$c/px-t-s")"; echo $((s / 2)) > "$c/px-t-new"; echo $((s - s / 2)) > "$c/px-t-s"
        [ -f "$c/split-keeps-focus" ] || echo p-new > "$c/focus-tb1"
        echo '{"pane":"p-new","terminal":"t-new"}';;
      pane.resize)
        [ "$(shown)" = tb1 ] || refused "that pane isn't on screen"
        px="$(flag --px "$@")"; [ "$(flag --direction "$@")" = up ] || px=$((0 - px))
        ppr="$(cat "$c/ppr")"; n=$(( $(cat "$c/px-t-new") - px ))
        [ "$n" -ge "$ppr" ] || n=$ppr  # a pane keeps one row at least
        echo "$n" > "$c/px-t-new";;
      pane.swap)
        if [ -n "$(flag --direction "$@")" ]; then
          [ "$(shown)" = tb1 ] || refused "pane.swap direction needs a pane in the shown tab"
          [ "$(flag --direction "$@")" = up ] || exit 1
        else
          [ "$(flag --target "$@")" = p-s ] || exit 1
        fi
        flag --pane "$@" > "$c/above";;
      pane.rename) flag --name "$@" > "$c/name-$(flag --pane "$@")";;
      pane.focus)
        [ "$(shown)" = tb1 ] || { echo tb1 > "$c/shown"; refused "the window was taken to a hidden tab"; }
        flag --pane "$@" > "$c/focus-tb1";;
      *) exit 1;;
    esac;;
  *) exit 1;;
esac
EOF
  cat > "$SBX/bin/sleep" <<EOF
#!/usr/bin/env bash
echo "sleep \$*" >> "$SBX/calls"
[ "\$1" = 1 ] || exit 0  # the loop's seconds are counted, and no other wait
n=\$(( \$(cat "$SBX/case/slept" 2>/dev/null || echo 0) + 1 ))
echo "\$n" > "$SBX/case/slept"
[ ! -x "$SBX/case/at-sleep-\$n" ] || "$SBX/case/at-sleep-\$n"
EOF
  chmod +x "$SBX/bin/sleep"
}

# A body with no paragraph to draw as its summary, so the cases that read it find the bar on the
# second line; the summary has cases of its own, with SUMMED.
BODY='Touches: src/x.sh

## Acceptance criteria

- [x] The first one is ticked.
- [ ] The second one is written over
      two lines in the body.
- [ ] The third one is open.

## Notes

- [ ] Not a criterion, under another heading.'

URL="https://github.com/owner/repo/issues/7"
issue() {  # $1 = its state, $2 = its body → what gh says of #7, on one line
  jq -cn --arg s "$1" --arg b "$2" --arg u "$URL" '{number: 7, title: "Make the thing", state: $s, body: $b, url: $u}'
}
says() { printf '%s\n' "$@" > "$SBX/case/issue-7"; }  # what GitHub says of #7 at each read, the last from there on
session() {  # $1 = reads hc says the session is live, $2 = its status word at each of them → finished after
  local i=0
  : > "$SBX/case/get-t-s"
  while [ "$i" -lt "$1" ]; do
    printf '{"address":"t-s","state":"live","status":{"app":"claude-code","state":"%s"}}\n' "$2" >> "$SBX/case/get-t-s"
    i=$((i + 1))
  done
  echo '{"address":"t-s","state":"finished","status":null}' >> "$SBX/case/get-t-s"
}
draw() {  # $1 = columns, $2 = rows: the pane's loop, run in the worktree until the session ends
  : > "$SBX/calls"
  (cd "$SBX/wt" && run env COLUMNS="$1" LINES="$2" bash "$PROGRESS" draw 7 t-s)
}
on() { : > "$SBX/calls"; (cd "$SBX/wt" && run bash "$PROGRESS" on "$@"); }
raw() {  # the last screen the pane painted, as it was written, its colours and links in it; in $1 when
         # it is given, a copy of what the pane wrote kept along the way
  local all home=$'\033[H' below=$'\033[J'
  all="$(cat "${1:-$SBX/out}")"
  all="${all##*"$home"}"
  all="${all%%"$below"*}"
  printf '%s\n' "$all"
}
screen() {  # the last screen the pane painted, its colours and links taken out and each line's end trimmed
  raw "$@" | sed -e $'s/\033\\[[0-9;?]*[A-Za-z]//g' -e $'s/\033]8;[^\033]*\033\\\\//g' -e 's/[[:space:]]*$//'
}
paints() { grep -o $'\033\\[H' "$SBX/out" | wc -l | tr -d ' '; }
line() { screen | sed -n "$1p"; }
gh_reads() { calls | grep -c '^gh issue view 7 '; }
widest() { screen | jq -R 'length' | sort -n | tail -1; }  # in characters, as the terminal counts them
texts() { sed -e 's/^ ○ //' -e 's/^ ✓ //' -e 's/^ ▸ //' -e 's/^   //'; }  # each line's text, its marker or indent out
kept() { printf '%s/progress' "$(g -C "$SBX/wt" rev-parse --absolute-git-dir)"; }

# What the pane draws: the number and the title, a bar with what is done, how the session is as hc
# has it, and every criterion in full, ✓ ticked and ○ open, those under another heading left out.
checkout
says "$(issue OPEN "$BODY")"
session 1 working
draw 100 30
assert_eq 0 "$(status)" "draw: exit 0 once the session ends"
assert_eq " #7 ↗  Make the thing" "$(line 1)" "the issue's number and title"
assert_eq yes "$(line 2 | grep -qE '^ (━)+  1/3 done   ● working$' && echo yes || echo "no, $(line 2)")" \
  "a bar with n/m done, and that the session works"
assert_eq "
 ✓ The first one is ticked.
 ○ The second one is written over two lines in the body.
 ○ The third one is open." "$(screen | sed -n '3,$p')" "every criterion, ✓ ticked and ○ open, a criterion over two lines read as one"
for word in blocked:'waiting for you' error:'waiting for you' idle:idle done:idle; do
  session 1 "${word%%:*}"
  draw 100 30
  assert_eq yes "$(line 2 | grep -qE "done   ● ${word#*:}\$" && echo yes || echo "no, $(line 2)")" \
    "hc's ${word%%:*} reads as ${word#*:}"
done

# A body written in GitHub's editor ends its lines in CR LF, and a criterion over several lines is
# still one.
says "$(issue OPEN $'## Acceptance criteria\r\n\r\n- [ ] Split over\r\n      three lines\r\n  in the body.\r\n- [X] Ticked with a capital.\r\n')"
session 1 working
draw 100 30
assert_eq " ○ Split over three lines in the body.
 ✓ Ticked with a capital." "$(screen | sed -n '4,$p')" "CR LF read as the line's end"

# A criterion longer than the pane is wide goes on over lines of its own, indented under its text,
# and no line reaches the pane's last column.
long="The pane reads the issue again about every fifteen seconds and redraws, and a read GitHub drops keeps the last drawing."
says "$(issue OPEN "## Acceptance criteria
- [ ] $long")"
session 1 working
draw 40 30
assert_eq "$long" "$(screen | sed -n '4,$p' | texts | paste -sd ' ' -)" "a long criterion is drawn in full"
assert_eq yes "$(line 4 | grep -q '^ ○ [^ ]' && echo yes || echo no)" "its marker on its first line"
assert_eq yes "$(screen | sed -n '5,$p' | grep -qv '^   [^ ]' && echo no || echo yes)" "and its other lines under its text"
assert_eq yes "$([ "$(widest)" -le 39 ] && echo yes || echo "no, $(widest)")" "within the pane, its last column left empty"

# A closed issue says so.
says "$(issue CLOSED "$BODY")"
session 1 idle
draw 100 30
assert_eq yes "$(line 2 | grep -qE '1/3 done   ● idle   closed$' && echo yes || echo "no, $(line 2)")" "a closed issue reads as closed"

# Under the title, what the issue is about: the first paragraph under `## What to build`, read as one
# line, without the marks Markdown writes around code and bold, and the code drawn bright in the
# summary's grey.
SUMMED='Touches: src/x.sh

## Problem

A paragraph above What to build, which is not drawn.

## What to build

The pane says what `its issue` is **about**,
over two lines of the body.

A second paragraph, which is not drawn.

## Acceptance criteria

- [x] The first one is ticked.
- [ ] The second one is open.'
checkout
says "$(issue OPEN "$SUMMED")"
session 1 working
draw 100 30
assert_eq " The pane says what its issue is about, over two lines of the body." "$(line 2)" \
  "the first paragraph under What to build, under the title, without its backticks and **"
assert_eq yes "$(line 3 | grep -qE '^ (━)+  1/2 done   ● working$' && echo yes || echo "no, $(line 3)")" "and the bar beneath it"
soft=$'\033[38;2;180;182;190m' bright=$'\033[38;2;236;236;240m'
assert_eq yes "$(case "$(raw | sed -n 2p)" in (*"${soft}The pane says what ${bright}its issue${soft} is about,"*) echo yes;; (*) echo no;; esac)" \
  "its code drawn bright, the rest in the summary's grey"

# At most three lines, the third cut with "…", and none of them past the pane.
long="The pane says what its issue is about in a paragraph written long enough to go over more than three lines of a pane this narrow, so it is cut."
says "$(issue OPEN "## What to build

$long

## Acceptance criteria
- [ ] One.")"
session 1 working
draw 40 30
drawn="$(screen | sed -n '2,4p' | sed 's/^ //' | paste -sd ' ' -)"
assert_eq yes "$(case "$drawn" in (*…) [[ "$long" == "${drawn%…}"* ]] && echo yes || echo "no, $drawn";; (*) echo "no, $drawn";; esac)" \
  "a long summary is three lines, cut with …"
assert_eq yes "$(line 5 | grep -qE '^ (━)+  0/1 done' && echo yes || echo "no, $(line 5)")" "and the bar on the line after them"
assert_eq yes "$([ "$(widest)" -le 39 ] && echo yes || echo "no, $(widest)")" "every line within the pane"

# A body without that heading gives its first paragraph that is not a Touches: line or a heading,
# and a list is no paragraph.
says "$(issue OPEN $'Touches: src/x.sh\r\n\r\n## Problem Statement\r\n\r\n- A list, which is no paragraph.\r\n\r\nA baker makes a crème brûlée\r\nby browning the sugar.\r\n\r\n## Acceptance criteria\r\n\r\n- [ ] One.\r\n')"
session 1 working
draw 100 30
assert_eq " A baker makes a crème brûlée by browning the sugar." "$(line 2)" "a body without What to build: its first paragraph"

# A What to build with no paragraph draws none, not the next section's, and leaves no line empty.
says "$(issue OPEN "## What to build

## Acceptance criteria

- [ ] One.

## Notes

A paragraph under another heading.")"
session 1 working
draw 100 30
assert_eq yes "$(line 2 | grep -qE '^ (━)+  0/1 done' && echo yes || echo "no, $(line 2)")" "no summary: the bar under the title"
assert_eq 0 "$(screen | grep -c 'another heading')" "and no paragraph of another section"

# It is read with the rest of the issue, every fifteen seconds.
says "$(issue OPEN "## What to build

What it was about.

## Acceptance criteria
- [ ] One.")" "$(issue OPEN "## What to build

What it is about now.

## Acceptance criteria
- [ ] One.")"
session 16 working
draw 100 30
assert_eq " What it is about now." "$(line 2)" "a summary rewritten on GitHub is drawn at the next read"

# The issue's number is the way to it: #7 ↗, orange and underlined, an OSC 8 link to the url GitHub
# gives, which Herdr opens on a Cmd-click. The url is never written out, and the link's escapes take
# no room on the line, so a long title is still cut where the pane ends.
checkout
says "$(jq -cn --arg b "$BODY" --arg u "$URL" \
  '{number: 7, title: "A title written long enough to be cut where this pane ends", state: "OPEN", body: $b, url: $u}')"
session 1 working
draw 40 30
first="$(raw | sed -n 1p)" open=$'\033]8;;'"$URL"$'\033\\' close=$'\033]8;;\033\\'
linked="${first#*"$open"}" linked="${linked%%"$close"*}"
assert_eq yes "$(case "$first" in (*"$open"*"$close"*) echo yes;; (*) echo no;; esac)" "the number is a link to the issue's url"
assert_eq "#7 ↗" "$(printf '%s' "$linked" | sed $'s/\033\\[[0-9;]*m//g')" "around #7 ↗ and nothing else"
assert_eq "yes yes" "$(case "$linked" in (*$'\033[38;2;226;130;95m'*) echo yes;; (*) echo no;; esac) $(case "$linked" in (*$'\033[4m'*) echo yes;; (*) echo no;; esac)" \
  "orange and underlined"
assert_eq 0 "$(screen | grep -c 'github.com')" "the url is not written out"
assert_eq yes "$(line 1 | grep -q '^ #7 ↗  A title.*…$' && echo yes || echo "no, $(line 1)")" "a long title is cut"
assert_eq yes "$([ "$(widest)" -le 39 ] && echo yes || echo "no, $(widest)")" "within the pane, the link's escapes not counted"

# A read with no url, as one kept from before the pane asked for it, or a url that is not one,
# draws the number alone, with no link.
for url in null '"https://github.com/x\u001b]8;;\u0007"'; do
  says "$(jq -cn --arg b "$BODY" --argjson u "$url" '{number: 7, title: "Make the thing", state: "OPEN", body: $b, url: $u}')"
  session 1 working
  draw 100 30
  assert_eq " #7  Make the thing" "$(line 1)" "a url of $url: the number alone"
  assert_eq 0 "$(raw | grep -c $'\033]8;')" "and no link"
done

# The criterion the agent is on: named by its number, kept in the worktree's own git directory, and
# nothing written to the tree or to GitHub.
checkout
says "$(issue OPEN "$BODY")"
on 2
assert_eq 0 "$(status)" "on: exit 0"
assert_eq "#7: on criterion 2: The second one is written over two lines in the body." "$(out)" "and it says which, in full"
assert_eq '{"criterion":2,"text":"The second one is written over two lines in the body."}' \
  "$(jq -c . "$(kept)/on" 2>/dev/null)" "kept in the worktree's git directory, with its text"
assert_eq "" "$(g -C "$SBX/wt" status --porcelain)" "git status stays clean"
assert_eq "gh issue view 7 --json number,title,state,body,url" "$(calls | grep '^gh ')" "and GitHub is only read"
session 1 working
draw 100 30
assert_eq " ▸ The second one is written over two lines in the body.
   working on this" "$(screen | sed -n '5,6p')" "the criterion it is on is marked, with working on this beneath"
assert_eq "1 1" "$(screen | grep -c '▸') $(screen | grep -c 'working on this')" "and no other"
assert_eq yes "$(grep -q $'\033\\[48;2;' "$SBX/out" && echo yes || echo no)" "on a band of its own"
assert_eq 99 "$(grep '▸' "$SBX/out" | tail -1 | sed $'s/\033\\[[0-9;?]*[A-Za-z]//g' | jq -R length)" \
  "which reaches across the pane to its last column but one"

on 1
assert_eq 1 "$(status)" "naming a ticked criterion: exit 1"
assert_eq 2 "$(jq -r .criterion "$(kept)/on")" "and the one named before stands"
on 4
assert_eq 2 "$(status)" "naming a criterion the issue does not have: exit 2"
on x
assert_eq 2 "$(status)" "naming one by something else than its number: exit 2"
(cd "$SBX/unlinked" && run bash "$PROGRESS" on 2)
assert_eq 1 "$(status)" "on, in a worktree linked to no issue: exit 1"

# The mark follows its criterion's text when the body moves it, and lapses once it is ticked.
says "$(issue OPEN "${BODY/- \[x\] The first/- [ ] A new one goes first.
- [x] The first}")"
session 1 working
draw 100 30
assert_eq " ▸ The second one is written over two lines in the body." "$(screen | grep '▸')" "a criterion moved down keeps its mark"
says "$(issue OPEN "${BODY/- \[ \] The second/- [x] The second}")"
session 1 working
draw 100 30
assert_eq "0 0" "$(screen | grep -c '▸') $(screen | grep -c 'working on this')" "once it is ticked, none is marked"
says "$(issue OPEN "${BODY/The second one/The other one}")"
session 1 working
draw 100 30
assert_eq 0 "$(screen | grep -c '▸')" "a criterion whose text is gone takes its mark with it"
rm "$(kept)/on"
says "$(issue OPEN "$BODY")"
session 1 working
draw 100 30
assert_eq 0 "$(screen | grep -c '▸')" "when the agent has said nothing, none is marked"

# Read again about every fifteen seconds, hc's status and the mark every second, and painted only
# when something changed, over what was there rather than after a clear.
checkout
says "$(issue OPEN "$BODY")"
session 31 working
draw 100 30
assert_eq 3 "$(gh_reads)" "thirty-one seconds read GitHub three times"
assert_eq 15 "$(calls | awk '/^gh issue view/ { n++ } n == 1 && /^sleep 1$/ { s++ } END { print s }')" \
  "fifteen seconds apart"
assert_eq 2 "$(paints)" "the number at once, the drawing once read, and nothing after it that did not change"
assert_eq 0 "$(grep -c $'\033\\[2J' "$SBX/out")" "never a clear of the whole screen"
printf '{"address":"t-s","state":"live","status":{"state":"working"}}\n%.0s' 1 2 3 > "$SBX/case/get-t-s"
printf '{"address":"t-s","state":"live","status":{"state":"idle"}}\n%.0s' 1 2 3 >> "$SBX/case/get-t-s"
echo '{"address":"t-s","state":"finished"}' >> "$SBX/case/get-t-s"
draw 100 30
assert_eq 2 "$(paints)" "a session that stops working is painted again"
assert_eq yes "$(line 2 | grep -q '● idle$' && echo yes || echo no)" "and says so"
printf '#!/usr/bin/env bash\nbash "%s" on 3 > /dev/null\n' "$PROGRESS" > "$SBX/case/at-sleep-2"
chmod +x "$SBX/case/at-sleep-2"
rm -f "$SBX/case/slept"
session 4 working
draw 100 30
assert_eq " ▸ The third one is open." "$(screen | grep '▸')" "a criterion named while the pane runs is marked within a second"
assert_eq "2 2" "$(paints) $(gh_reads)" "without the pane reading GitHub again: one read is the pane's, one the agent's"
rm "$SBX/case/at-sleep-2"

# A read GitHub drops keeps the last drawing, with a line that says so.
checkout
says "$(issue OPEN "$BODY")" fail
session 16 working
draw 100 30
assert_eq 2 "$(gh_reads)" "GitHub read twice"
assert_eq " ✓ The first one is ticked." "$(line 4)" "the drawing stands after a dropped read"
assert_eq yes "$(line 3 | grep -q '^ GitHub did not answer at [0-9:]*; this is #7 as read at [0-9:]*$' && echo yes || echo "no, $(line 3)")" \
  "with a line saying the read failed"
session 1 working
draw 100 30
assert_eq " ✓ The first one is ticked." "$(line 4)" "a pane whose first read fails draws the last read kept"
assert_eq yes "$(line 3 | grep -q '^ GitHub did not answer' && echo yes || echo no)" "and says GitHub did not answer"
assert_eq 2 "$(paints)" "painted before GitHub is asked, and again once it has not answered"
rm "$(kept)/issue.json"
session 1 working
draw 100 30
assert_eq " #7" "$(line 1)" "a pane that has never read the issue draws its number"
assert_eq yes "$(screen | grep -q 'GitHub did not answer' && echo yes || echo no)" "and why there is no more: never an empty pane"

# When the list does not fit, the head stands at the top and the list fills the pane beneath it:
# every criterion is drawn whole, the ticked ones too, and nothing folds.
checkout
ticked="A ticked criterion, written long enough to go over three lines of a pane this narrow."
open="An open criterion, written long enough to go over three lines of a pane this narrow too."
TALL="## Acceptance criteria
- [x] $ticked
- [x] $ticked
- [x] $ticked
- [x] $ticked
- [ ] $open"
says "$(issue OPEN "$TALL")"
session 1 working
draw 40 18
assert_eq 18 "$(screen | wc -l | tr -d ' ')" "a list that fits is drawn whole"
assert_eq 0 "$(screen | grep -c '…$')" "and nothing folds"
session 1 working
draw 40 10
listed() { screen | sed -n "$1"',$p' | grep -v '^ [↑↓] ' | texts | paste -sd ' ' -; }  # $1 = the list's first line → its criteria's texts
assert_eq 10 "$(screen | wc -l | tr -d ' ')" "a list that does not fit fills the pane"
assert_eq " #7 ↗  Make the thing" "$(line 1)" "under the head, which stands at the top"
assert_eq yes "$(line 2 | grep -qE '^ (━)+  4/5 done   ● working$' && echo yes || echo "no, $(line 2)")" "its bar with it"
assert_eq "0 0" "$(screen | grep -c '…$') $(screen | grep -c 'more lines')" "nothing folds"
assert_eq yes "$(case "$(listed 4)" in (*"$ticked"*) echo yes;; (*) echo "no, $(listed 4)";; esac)" "a ticked criterion is drawn whole"
assert_eq yes "$([ "$(widest)" -le 39 ] && echo yes || echo "no, $(widest)")" "and every line within the pane"

# The summary stands in the head, above the list, and so does the line saying a read failed.
summary="A summary that stands above the list, on two lines."
says "$(issue OPEN "## What to build

$summary

$TALL")"
session 1 working
draw 40 12
assert_eq 12 "$(screen | wc -l | tr -d ' ')" "a list that does not fit under a summary fills the pane"
assert_eq "$summary" "$(screen | sed -n '2,3p' | sed 's/^ //' | paste -sd ' ' -)" "the summary whole, in the head"
assert_eq 0 "$(screen | grep -c '…$')" "and nothing folds"
says "$(issue OPEN "$TALL")" fail
session 16 working
draw 40 10
assert_eq yes "$(line 3 | grep -q '^ GitHub did not answer at ' && echo yes || echo "no, $(line 3)")" \
  "a read that failed says so under the bar, above the list"
assert_eq "10 yes" "$(screen | wc -l | tr -d ' ') $(case "$(listed 4)" in (*"$ticked"*) echo yes;; (*) echo no;; esac)" "and the list fills the pane beneath it"

# What is not in view is counted on a dim line of its own at the top of the list, ↑, and at its foot,
# ↓: the criteria not wholly in view on that side, a criterion cut by the edge among them, and each
# line only when there is one. A pane of forty columns and twelve rows holds the head's three lines
# and nine of the list.
crits() {  # $1 = how many are ticked, $2 = how many there are → a body of criteria, "Criterion <i>." each
  local i=1 body="## Acceptance criteria"
  while [ "$i" -le "$2" ]; do
    if [ "$i" -le "$1" ]; then body="$body
- [x] Criterion $i."; else body="$body
- [ ] Criterion $i."; fi
    i=$((i + 1))
  done
  printf '%s' "$body"
}
checkout
says "$(issue OPEN "$(crits 20 20)")"
session 1 working
draw 40 12
assert_eq "12|Criterion 1.|Criterion 8.| ↓ 12 criteria below|0" \
  "$(screen | wc -l | tr -d ' ')|$(line 4 | texts)|$(line 11 | texts)|$(line 12)|$(screen | grep -c '^ ↑ ')" \
  "a list at its top: the criteria that fit, and beneath them how many are below, none above"
dim=$'\033[38;2;139;141;152m'
assert_eq yes "$(case "$(raw | sed -n 12p)" in (" ${dim}↓ 12 criteria below"*) echo yes;; (*) echo no;; esac)" \
  "dim, the colour of an open criterion, its arrow where a criterion has its mark"
says "$(issue OPEN "$(crits 7 7)
- [x] $ticked")"
session 1 working
draw 40 12
assert_eq " ✓ A ticked criterion, written long| ↓ 1 criterion below" "$(line 11)|$(line 12)" \
  "a criterion the foot cuts is below, and one is 1 criterion"
says "$(issue OPEN "$(crits 4 20)")"
on 12
session 1 working
draw 40 12
assert_eq " ↑ 10 criteria above| ↓ 4 criteria below" "$(line 4)|$(line 12)" "a list with criteria on both sides says both"
says "$(issue OPEN "$(crits 2 20)")"
on 3
session 1 working
draw 40 12
assert_eq " ↑ 1 criterion above" "$(line 4)" "and 1 criterion above for one"
rm "$(kept)/on"
says "$(issue OPEN "$BODY")"
session 1 working
draw 100 30
assert_eq 0 "$(screen | grep -c '^ [↑↓] ')" "a list that fits says neither"

# Where the list stands: the criterion the agent named wholly in view, with the one before it above
# it where that fits; with none named, the first open criterion; at the top when every one is ticked.
# When the agent names another while the pane runs, the list moves to that one.
checkout
says "$(issue OPEN "$(crits 4 20)")"
session 1 working
draw 40 12
assert_eq " ↑ 3 criteria above| ✓ Criterion 4.| ○ Criterion 5." "$(line 4)|$(line 5)|$(line 6)" \
  "with none named, the list stands at the first open criterion, the one before it above it"
says "$(issue OPEN "$(crits 20 20)")"
session 1 working
draw 40 12
assert_eq " ✓ Criterion 1." "$(line 4)" "and at the top when every one is ticked"
says "$(issue OPEN "$(crits 4 20)")"
on 12
session 1 working
draw 40 12
assert_eq " ○ Criterion 11.| ▸ Criterion 12.|   working on this" "$(line 5)|$(line 6)|$(line 7)" \
  "the criterion named in view, the one before it above it"
on 20
session 1 working
draw 40 12
assert_eq " ↑ 13 criteria above| ▸ Criterion 20.|   working on this|0" "$(line 4)|$(line 11)|$(line 12)|$(screen | grep -c '^ ↓ ')" \
  "one near the end: the list stands at its last line, and no further"
says "$(issue OPEN "## Acceptance criteria
- [x] $ticked
- [x] $ticked
- [x] $ticked
- [x] $ticked
- [ ] $open
- [ ] Criterion 6.
- [ ] Criterion 7.
- [ ] Criterion 8.")"
on 5
session 1 working
draw 40 9
assert_eq " ↑ 4 criteria above|$open|   working on this| ↓ 3 criteria below" \
  "$(line 4)|$(screen | sed -n 5,7p | texts | paste -sd ' ' -)|$(line 8)|$(line 9)" \
  "one too tall for the criterion before it to fit as well: the list stands at it, wholly in view"
says "$(issue OPEN "$(crits 4 20)")"
on 6
printf '#!/usr/bin/env bash\nbash "%s" on 15 > /dev/null\n' "$PROGRESS" > "$SBX/case/at-sleep-2"
chmod +x "$SBX/case/at-sleep-2"
rm -f "$SBX/case/slept"
session 4 working
draw 40 12
assert_eq " ○ Criterion 14.| ▸ Criterion 15." "$(line 5)|$(line 6)" "a criterion named while the pane runs: the list moves to it"
rm "$SBX/case/at-sleep-2" "$(kept)/on"

# The pane closes with the session: its loop ends when hc says the session finished or knows it no
# longer, and gives the terminal back as it found it.
checkout
says "$(issue OPEN "$BODY")"
session 3 working
draw 100 30
assert_eq "0 3" "$(status) $(calls | grep -c '^sleep ')" "the loop ends at the first read after the session finished"
assert_eq yes "$(tail -c 8 "$SBX/out" | grep -q $'\033\\[?1049l' && echo yes || echo no)" "and leaves the alternate screen"
echo gone > "$SBX/case/get-t-s"
draw 100 30
assert_eq "0 0" "$(status) $(gh_reads)" "a session hc no longer knows ends it at once"

# The pane echoes nothing. What its terminal is sent — the arrows Herdr makes of a scroll, a key, an
# interrupt — is not echoed and ends nothing, in a list that fits, as this one does, draws nothing,
# is read away so it never piles up, and the terminal is given back as it was when the loop ends.
# Only a terminal shows that, so the pane runs in one script(1) makes, which is sent each batch once
# the loop has begun a given second.
if [ "$(uname)" = Darwin ]; then
  checkout
  says "$(issue OPEN "$BODY")"
  session 4 working
  cat > "$SBX/pane.sh" <<EOF
stty rows 30 cols 100
stty -a > "$SBX/case/tty-before"
cd "$SBX/wt" && bash "$PROGRESS" draw 7 t-s
echo \$? > "$SBX/case/drew"
stty -a > "$SBX/case/tty-after"
stty -echo -icanon -isig min 0 time 0
dd bs=256 count=1 2> /dev/null > "$SBX/case/left"
: > "$SBX/case/ended"
EOF
  for k in 1 2 3 4; do  # at the loop's first second the arrows and a key, at its second an interrupt,
                        # which a terminal that takes it flushes all it was sent with, at its third
                        # arrows, and at its last, after which the session ends, arrows again
    cat > "$SBX/case/at-sleep-$k" <<EOF
#!/usr/bin/env bash
: > "$SBX/case/ready-$k"
i=0; until [ -f "$SBX/case/sent-$k" ] || [ \$i -ge 100 ]; do /bin/sleep 0.05; i=\$((i + 1)); done
/bin/sleep 0.3
EOF
    chmod +x "$SBX/case/at-sleep-$k"
  done
  waits() { local i=0; until [ -f "$1" ] || [ "$i" -ge 200 ]; do command sleep 0.05; i=$((i + 1)); done; }
  : > "$SBX/calls"
  { waits "$SBX/case/ready-1"; printf '\033[A\033[A\033[BQ'; : > "$SBX/case/sent-1"
    waits "$SBX/case/ready-2"; printf '\003'; : > "$SBX/case/sent-2"
    waits "$SBX/case/ready-3"; printf '\033[B\033[B'; : > "$SBX/case/sent-3"
    waits "$SBX/case/ready-4"; printf '\033[A'; : > "$SBX/case/sent-4"
    waits "$SBX/case/ended"
  } | run script -q /dev/null bash "$SBX/pane.sh"
  assert_eq "0 4" "$(cat "$SBX/case/drew" 2>/dev/null) $(calls | grep -c '^sleep 1$')" \
    "the loop runs to the session's end, an interrupt sent to it or not"
  assert_eq "0 0 0" "$(grep -c '\^' "$SBX/out") $(grep -c $'\033\\[[AB]' "$SBX/out") $(grep -c Q "$SBX/out")" \
    "a scroll's arrows and a key are not echoed"
  assert_eq 2 "$(paints)" "and draw nothing: the drawing stands as it was"
  assert_eq 0 "$(wc -c < "$SBX/case/left" | tr -d ' ')" "what was sent is read away, none of it left"
  # pendin is the terminal's state, not a setting: the system sets it whenever a terminal goes back
  # to reading lines, so a terminal given back as it was has it.
  settings() { sed 's/-\{0,1\}pendin//' "$1"; }
  assert_eq "$(settings "$SBX/case/tty-before")" "$(settings "$SBX/case/tty-after")" "and the terminal is given back as it was"
  rm "$SBX/case/at-sleep-1" "$SBX/case/at-sleep-2" "$SBX/case/at-sleep-3" "$SBX/case/at-sleep-4"

  # The list scrolls. The wheel, which Herdr sends as arrows, and the arrow keys and Page Up and Page
  # Down move it a line or a page at a time and no further than its first and last lines, while the
  # head stands still; and at once: each second's keys are sent while that second lasts, and the screen
  # is kept before it ends, once the pane has painted again, or half a second after keys that should
  # move nothing. Where it was scrolled to the list stays, through a change of status and a read of the
  # issue, until the agent names another criterion; a read that leaves it shorter than where it stood
  # stops it at its last line. Twelve rows and forty columns hold the head's three lines and nine of
  # the list, and a page is the seven lines between the two that say what is out of view.
  seconds() {  # the script a second of the case runs, in the case's folder
    cat > "$SBX/case/second" <<'EOF'
#!/usr/bin/env bash
# $1 = a second of the pane's loop, $2 = what happens in it: moves, keys sent that move the list;
# stays, keys sent that move nothing; looks; or names, the agent naming criterion $4 with the script
# $3. What the pane wrote is kept as the second begins, as before-<second>, and as it ends, as
# out-<second>.
c="$(cd "$(dirname "$0")" && pwd)"
ends() { grep -o $'\033\\[J' "$c/../out" | wc -l | tr -d ' '; }  # the paints written whole
/bin/sleep 0.2  # what the pane painted before the second began, on its way through script(1)
cp "$c/../out" "$c/before-$1"; was=$(ends)
case "$2" in
  moves|stays)
    : > "$c/ready-$1"
    i=0; until [ -f "$c/sent-$1" ] || [ $i -ge 100 ]; do /bin/sleep 0.05; i=$((i + 1)); done
    if [ "$2" = moves ]; then
      i=0; until [ "$(ends)" -gt "$was" ] || [ $i -ge 60 ]; do /bin/sleep 0.05; i=$((i + 1)); done
    else
      /bin/sleep 0.5
    fi;;
  names) bash "$3" on "$4" > /dev/null;;
esac
cp "$c/../out" "$c/out-$1"
EOF
    chmod +x "$SBX/case/second"
  }
  in_second() {  # $1 = a second, the rest what happens in it, as the second's script takes it
    { printf '#!/usr/bin/env bash\nexec %q' "$SBX/case/second"; printf ' %q' "$@"; echo; } > "$SBX/case/at-sleep-$1"
    chmod +x "$SBX/case/at-sleep-$1"
  }
  sends() { waits "$SBX/case/ready-$1"; printf "$2"; : > "$SBX/case/sent-$1"; }  # $1 = a second, $2 = its keys
  kept_at() { screen "$SBX/case/$1" | sed -n "$2p"; }  # $1 = what was kept, $2 = a line of its screen
  where() { printf '%s|%s|%s' "$(kept_at "out-$1" 4)" "$(kept_at "out-$1" 5 | texts)" "$(kept_at "out-$1" 12)"; }
  ends_in() { grep -o $'\033\\[J' "$SBX/case/out-$1" | wc -l | tr -d ' '; }
  checkout
  says "$(issue OPEN "$(crits 4 30)")" "$(issue OPEN "$(crits 5 30)")" "$(issue OPEN "$(crits 5 15)")"
  { printf '{"address":"t-s","state":"live","status":{"state":"working"}}\n%.0s' $(seq 1 8)
    printf '{"address":"t-s","state":"live","status":{"state":"idle"}}\n%.0s' $(seq 9 37)
    echo '{"address":"t-s","state":"finished"}'; } > "$SBX/case/get-t-s"
  cat > "$SBX/pane.sh" <<EOF
stty rows 12 cols 40
cd "$SBX/wt" && bash "$PROGRESS" draw 7 t-s
: > "$SBX/case/ended"
EOF
  seconds
  for k in 1 2 3 5 6 17 34; do in_second "$k" moves; done
  for k in 4 7; do in_second "$k" stays; done
  for k in 9 16 31 33 36; do in_second "$k" looks; done
  in_second 32 names "$PROGRESS" 6
  in_second 35 names "$PROGRESS" 6
  : > "$SBX/calls"
  { sends 1 '\033[B\033[B\033[B'; sends 2 '\033[6~'; sends 3 '\033[6~\033[6~'; sends 4 '\033[B\033OB'
    sends 5 '\033OA\033[5~'; sends 6 '\033[5~\033[5~\033[5~'; sends 7 '\033[A'
    sends 17 '\033[6~\033[6~\033[6~\033[6~'; sends 34 '\033[B'
    waits "$SBX/case/ended"
  } | run script -q /dev/null bash "$SBX/pane.sh"
  assert_eq "0 37" "$(status) $(calls | grep -c '^sleep 1$')" "the loop runs its seconds to the session's end"
  assert_eq " ↑ 3 criteria above| ↑ 6 criteria above|Criterion 7.| ↓ 17 criteria below" \
    "$(kept_at before-1 4)|$(where 1)" "the wheel's three arrows move the list three lines, at once"
  assert_eq "$(screen "$SBX/case/before-1" | sed -n 1,3p)" "$(screen "$SBX/case/out-1" | sed -n 1,3p)" "while the head stands still"
  assert_eq " ↑ 13 criteria above|Criterion 14.| ↓ 10 criteria below" "$(where 2)" "Page Down moves it a page"
  assert_eq " ↑ 22 criteria above|Criterion 23.| ○ Criterion 30." "$(where 3)" "two more stop it at its last line"
  assert_eq "$(ends_in 3)|$(where 3)" "$(ends_in 4)|$(where 4)" "where the arrow down, as ESC O B too, moves nothing"
  assert_eq " ↑ 14 criteria above|Criterion 15.| ↓ 9 criteria below" "$(where 5)" "the arrow up, as ESC O A too, and Page Up move it back"
  assert_eq " ✓ Criterion 1.|Criterion 2.| ↓ 22 criteria below" "$(where 6)" "three Page Ups stop it at its first line"
  assert_eq "$(ends_in 6)|$(where 6)" "$(ends_in 7)|$(where 7)" "where the arrow up moves nothing"
  assert_eq "" "$(for k in 2 3 5 6; do [ "$(screen "$SBX/case/out-$k" | sed -n 1,3p)" = "$(screen "$SBX/case/out-1" | sed -n 1,3p)" ] || echo "$k"; done)" \
    "and the head stands still through all of it"
  assert_eq " ✓ Criterion 1.|yes" "$(kept_at out-9 4)|$(kept_at out-9 2 | grep -q '● idle$' && echo yes || echo no)" \
    "a change of the session's status is painted, and the list stays where it was scrolled to"
  assert_eq " ✓ Criterion 1.|yes" "$(kept_at out-16 4)|$(kept_at out-16 2 | grep -q ' 5/30 done ' && echo yes || echo no)" \
    "and through a read of the issue, rather than standing at the first open criterion"
  assert_eq " ↑ 22 criteria above| ↑ 7 criteria above|Criterion 8.| ○ Criterion 15." "$(kept_at out-17 4)|$(where 31)" \
    "a read that leaves the list shorter than where it was scrolled to stops it at its last line"
  assert_eq " ↑ 4 criteria above| ✓ Criterion 5.| ▸ Criterion 6." "$(kept_at out-33 4)|$(kept_at out-33 5)|$(kept_at out-33 6)" \
    "the agent naming another criterion moves the list to it"
  assert_eq " ↑ 5 criteria above| ↑ 5 criteria above" "$(kept_at out-34 4)|$(kept_at out-36 4)" \
    "and once it is scrolled from there, naming the same one again leaves it"
  assert_eq 0 "$(grep -c -e $'\033\\[[AB56]' -e $'\033O' -e '\^\[' "$SBX/out")" "nothing the pane is sent is echoed"
  assert_eq "1049h 1049l 25h 25l 7h 7l" "$(grep -o $'\033\\[?[0-9;]*[hl]' "$SBX/out" | tr -d $'\033[?' | sort -u | paste -sd ' ' -)" \
    "and it asks the terminal for no mouse reports and leaves alternate scroll on: its modes are the screen's, the cursor's and the wrap's"
else
  stands_down_in_part "the pane's terminal is checked in a terminal made by script(1) as a Mac has it, and this is not one"
fi

# The same drawing under the bash macOS ships, 3.2, which a pane may be started with.
if /bin/bash -c '[ "${BASH_VERSINFO[0]}" -lt 4 ]' 2>/dev/null; then
  checkout
  says "$(issue OPEN "$BODY")"
  on 2
  session 1 working
  draw 100 30
  expected="$(screen)"
  session 1 working
  (cd "$SBX/wt" && run env COLUMNS=100 LINES=30 /bin/bash "$PROGRESS" draw 7 t-s)
  assert_eq "$expected" "$(screen)" "bash 3.2 draws what a current bash draws"
  says "$(issue OPEN "$SUMMED")"
  session 1 working
  draw 40 30
  expected="$(raw)"
  session 1 working
  (cd "$SBX/wt" && run env COLUMNS=40 LINES=30 /bin/bash "$PROGRESS" draw 7 t-s)
  assert_eq "$expected" "$(raw)" "and the same summary and link, to the escape"
  # And it scrolls the list at once, though it waits for a key a whole second at most.
  if [ "$(uname)" = Darwin ]; then
    checkout
    says "$(issue OPEN "$(crits 4 30)")"
    session 2 working
    cat > "$SBX/pane.sh" <<EOF
stty rows 12 cols 40
cd "$SBX/wt" && /bin/bash "$PROGRESS" draw 7 t-s
: > "$SBX/case/ended"
EOF
    seconds
    in_second 1 moves
    : > "$SBX/calls"
    { sends 1 '\033[B\033[B\033[B'; waits "$SBX/case/ended"; } | run script -q /dev/null bash "$SBX/pane.sh"
    assert_eq "0 2| ↑ 6 criteria above|Criterion 7.| ↓ 17 criteria below" "$(status) $(calls | grep -c '^sleep 1$')|$(where 1)" \
      "bash 3.2 moves the list at once too"
  fi
fi

# The same drawing under the jq at /usr/bin/jq, which on a Mac is Apple's 1.7.1: a pane gets it when
# the session's PATH has /usr/bin before any other jq, as a session hc starts has. Where it is the
# only jq, as on Linux, the pane draws with it both times.
if [ -x /usr/bin/jq ]; then
  checkout
  says "$(issue OPEN "$SUMMED")"
  on 2
  session 1 working
  draw 40 30
  expected="$(raw)"
  ln -s /usr/bin/jq "$SBX/bin/jq"
  session 1 working
  draw 40 30
  assert_eq " #7 ↗  Make the thing|$expected" "$(line 1)|$(raw)" "$(/usr/bin/jq --version) draws what the jq on the PATH draws"
fi

# place: a pane above the session, in its tab, named progress, as tall as its drawing and at most half
# the tab, and the keyboard back with the session.
placed() {  # a session of sixty rows in pane p-s of tab tb1, which has the keyboard, seventeen pixels a
            # row, eighty columns wide
  checkout
  echo 17 > "$SBX/case/ppr"; echo 80 > "$SBX/case/cols"; echo $((60 * 17)) > "$SBX/case/px-t-s"
  echo '{"spaces":[{"id":"sp1","tabs":[{"id":"tb1","terminals":[{"terminal":"t-s","pane":"p-s"}]}]}]}' > "$SBX/case/herdr-ls"
  echo p-s > "$SBX/case/focus-tb1"
  says "$(issue OPEN "$BODY")"
}
place() { : > "$SBX/calls"; (cd "$SBX/wt" && run bash "$PROGRESS" place 7 t-s); }
rows_new() { echo $(( $(cat "$SBX/case/px-t-new") / 17 )); }
herdr_do() { calls | grep '^herdr-app do ' | cut -d' ' -f3; }
refusals() { cat "$SBX/case/refusals" 2>/dev/null; }

# In the tab the window shows, a person's own session: all of it at once.
placed
place
assert_eq 0 "$(status)" "place: exit 0"
assert_eq "#7: its progress pane is open above t-s (t-new)" "$(out)" "and it says where"
assert_eq "herdr-app do pane.split --pane p-s --direction down" "$(calls | grep '^herdr-app do pane.split' | cut -d' ' -f1-7)" \
  "the session's pane is split down"
assert_eq "/usr/bin/env" "$(jq -r '.[0]' "$SBX/case/split-argv")" "the new pane runs on"
assert_eq yes "$(jq -r '.[1]' "$SBX/case/split-argv" | grep -q '^PATH=.' && echo yes || echo no)" "the PATH the session has"
assert_eq "bash $PROGRESS draw 7 t-s $SBX/wt" "$(jq -r '.[2:] | join(" ")' "$SBX/case/split-argv")" \
  "the loop that draws #7 over the session, in its worktree"
assert_eq "hc label t-new main.progress=7" "$(calls | grep '^hc label ')" "its terminal labelled with the issue"
assert_eq progress "$(cat "$SBX/case/name-p-new" 2>/dev/null)" "the pane named progress"
assert_eq "herdr-app do pane.swap --pane p-new --target p-s" "$(calls | grep '^herdr-app do pane.swap')" "swapped with the session's pane"
assert_eq p-new "$(cat "$SBX/case/above" 2>/dev/null)" "so it stands above the session"
assert_eq 7 "$(rows_new)" "as tall as its drawing, three lines and three criteria, and one for working on this"
assert_eq "herdr-app do pane.focus --pane p-s" "$(calls | grep 'pane.focus')" "the keyboard the split took is given back"
assert_eq p-s "$(cat "$SBX/case/focus-tb1")" "to the session"
assert_eq "" "$(refusals)" "and Herdr refused nothing"
assert_eq no "$([ -f "$(kept)/due.json" ] && echo yes || echo no)" "nothing is left due"

# A split that leaves the keyboard where it was: nothing is focused.
placed
: > "$SBX/case/split-keeps-focus"
place
assert_eq 0 "$(calls | grep -c 'pane.focus')" "a split that took no keyboard gives none back"

# In a tab the window does not show, as an agent started in the background always is: the pane is
# split, labelled, named and swapped above at once, which Herdr does there, and nothing else; the
# rows hc has there are not the tab's.
placed
echo tb2 > "$SBX/case/shown"; echo 120 > "$SBX/case/hidden-rows-t-s"; echo 40 > "$SBX/case/hidden-rows-t-new"
place
assert_eq 0 "$(status)" "place in a hidden tab: exit 0"
assert_eq "#7: its progress pane is open above t-s (t-new), and is sized once its tab is shown" "$(out)" "and it says so"
assert_eq "p-new progress" "$(cat "$SBX/case/above") $(cat "$SBX/case/name-p-new")" "the pane above the session, named progress"
assert_eq "pane.split pane.rename pane.swap" "$(herdr_do | paste -sd ' ' -)" "and nothing moved or focused"
assert_eq "" "$(refusals)" "nothing Herdr refuses in a hidden tab is asked"
assert_eq '{"tab":"tb1","pane":"p-s","new":"p-new","shell":"t-new"}' "$(jq -c . "$(kept)/due.json" 2>/dev/null)" \
  "its size and the keyboard left due, in the worktree's git directory"
assert_eq "" "$(g -C "$SBX/wt" status --porcelain)" "where git status does not see it"

# The pane's loop does what is due the first time the tab is shown, within its second, and never
# again: a border the person drags after it is theirs.
cat > "$SBX/case/at-sleep-3" <<EOF
#!/usr/bin/env bash
echo "-- the tab is shown" >> "$SBX/calls"; echo tb1 > "$SBX/case/shown"
EOF
cat > "$SBX/case/at-sleep-6" <<EOF
#!/usr/bin/env bash
cp "$SBX/case/px-t-new" "$SBX/case/px-fitted"; echo $((12 * 17)) > "$SBX/case/px-t-new"
echo "-- the border is dragged" >> "$SBX/calls"
EOF
chmod +x "$SBX/case/at-sleep-3" "$SBX/case/at-sleep-6"
session 40 working
draw 80 30
before() { calls | awk -v m="$1" '$0 == m { exit } { print }'; }  # the calls before a marker line
after() { calls | awk -v m="$1" 'seen { print } $0 == m { seen = 1 }'; }
assert_eq 0 "$(before '-- the tab is shown' | grep -c -e pane.resize -e pane.focus)" "nothing moved or focused while the tab is hidden"
assert_eq "" "$(refusals)" "nor anything asked that Herdr refuses there"
assert_eq yes "$(after '-- the tab is shown' | before '-- the border is dragged' | grep -q pane.resize && echo yes || echo no)" \
  "once the tab is shown, the pane is sized"
assert_eq 7 "$(( $(cat "$SBX/case/px-fitted") / 17 ))" "to its drawing, by the tab's rows and not the hidden ones"
assert_eq "herdr-app do pane.focus --pane p-s" "$(calls | grep pane.focus)" "and the keyboard given back to the session, once"
assert_eq p-s "$(cat "$SBX/case/focus-tb1")" "which has it"
assert_eq 0 "$(after '-- the border is dragged' | grep -c -e pane.resize -e pane.focus)" "a border dragged after it is left"
assert_eq 12 "$(rows_new)" "where the person put it"
assert_eq no "$([ -f "$(kept)/due.json" ] && echo yes || echo no)" "and nothing is due any more"
rm "$SBX/case/at-sleep-3" "$SBX/case/at-sleep-6"

# A tab never shown is never sized, and nothing is asked of Herdr that it refuses there.
placed
echo tb2 > "$SBX/case/shown"; echo 120 > "$SBX/case/hidden-rows-t-s"; echo 40 > "$SBX/case/hidden-rows-t-new"
place
session 20 working
draw 80 30
assert_eq "0 " "$(calls | grep -c -e pane.resize -e pane.focus) $(refusals)" "a pane whose tab stays hidden is left as split"
assert_eq yes "$([ -f "$(kept)/due.json" ] && echo yes || echo no)" "and its sizing still due"

# A list taller than half the tab: the pane stays at half.
placed
many="## Acceptance criteria"
for i in $(seq 1 40); do many="$many
- [ ] Criterion $i."; done
says "$(issue OPEN "$many")"
place
assert_eq "0 30" "$(status) $(rows_new)" "a pane whose drawing is taller than half the tab is half the tab"
assert_eq 0 "$(herdr_do | grep -c resize)" "and nothing is moved"

# The summary counts in the pane's height, as the criteria do.
placed
says "$(issue OPEN "## What to build

A summary long enough to take two lines of a pane eighty columns wide, which counts in its height as the criteria do.

## Acceptance criteria
- [x] The first one is ticked.
- [ ] The second one is open.")"
place
assert_eq "0 8" "$(status) $(rows_new)" "a pane with a summary of two lines is as tall as its drawing: three lines, the summary's two, two criteria and one for working on this"

# A pixel a row Herdr's font does not foretell is measured from the first move.
placed
echo 22 > "$SBX/case/ppr"; echo $((60 * 22)) > "$SBX/case/px-t-s"
place
assert_eq 7 "$(( $(cat "$SBX/case/px-t-new") / 22 ))" "a pane of rows taller than the font is still as tall as its drawing"
assert_eq yes "$([ "$(herdr_do | grep -c resize)" -le 4 ] && echo yes || echo no)" "in four moves at most"

# One per issue: a pane open for the issue is found, and no second one is opened.
placed
echo '{"terminals":[{"address":"t-p","name":null,"state":"live","status":null}]}' > "$SBX/case/ls"
place
assert_eq 0 "$(status)" "a pane open for the issue: exit 0"
assert_eq "#7: its progress pane is open (t-p)" "$(out)" "saying where"
assert_eq "hc ls --json --label main.progress=7" "$(calls | grep '^hc ls')" "found by its label"
assert_eq 0 "$(calls | grep -c '^herdr-app do ')" "and no second pane is opened"

# Herdr may not have taken the session in yet: asked ten times, half a second apart, then left.
placed
{ echo '{"spaces":[]}'; echo '{"spaces":[]}'; cat "$SBX/case/herdr-ls"; } > "$SBX/case/herdr-ls.next"
mv "$SBX/case/herdr-ls.next" "$SBX/case/herdr-ls"
place
assert_eq "0 3 2" "$(status) $(calls | grep -c '^herdr-app ls') $(calls | grep -c '^sleep 0.5')" \
  "a session Herdr takes in at the third ask is found"
placed
echo '{"spaces":[]}' > "$SBX/case/herdr-ls"
place
assert_eq "1 10" "$(status) $(calls | grep -c '^herdr-app ls')" "one it never shows in a pane: exit 1 after ten asks"
assert_eq 0 "$(calls | grep -c '^herdr-app do ')" "and nothing is opened"

# An issue with no criteria, or one GitHub will not give, opens nothing.
placed
says "$(issue OPEN "## What to build

No criteria here.")"
place
assert_eq "1 0" "$(status) $(calls | grep -c '^herdr-app')" "an issue with no criteria: exit 1, Herdr not asked"
placed
says fail
place
assert_eq "2 0" "$(status) $(calls | grep -c '^herdr-app')" "GitHub not answering: exit 2, Herdr not asked"
placed
: > "$SBX/case/split.fails"
place
assert_eq "2 0" "$(status) $(calls | grep -c '^hc label')" "a split Herdr refuses: exit 2, nothing labelled"

# open, the hook every session runs: it opens the pane in a Herdr tab, in a worktree linked to an
# issue with criteria, and does it behind the session's start, printing nothing and failing nothing.
hook() {  # $1 = where the session starts; the rest, its environment beyond the test's, which has
           # neither a terminal of hc's nor a project folder of Claude Code's
  local where=$1; shift
  echo '{"session_id":"s","cwd":"'"$where"'","source":"startup","hook_event_name":"SessionStart"}' > "$SBX/hook.json"
  (cd "$where" && run env -u HC_TERMINAL_ID -u CLAUDE_PROJECT_DIR "$@" bash "$PROGRESS" open < "$SBX/hook.json")
}
called() {  # $1 = a call's beginning → whether it is made within five seconds
  local i=0
  until calls | grep -q -- "^$1"; do
    [ "$i" -lt 100 ] || return 1
    i=$((i + 1)); command sleep 0.05
  done
}

placed
hook "$SBX/wt" HC_TERMINAL_ID=t-s CLAUDE_PROJECT_DIR="$SBX/wt"
assert_eq "0||" "$(status)|$(out)|$(err)" "open: exit 0, and nothing printed"
assert_eq yes "$(called 'herdr-app do pane.swap' && echo yes || echo no)" "and the pane is opened above the session"

placed
: > "$SBX/case/hold"
hook "$SBX/wt" HC_TERMINAL_ID=t-s CLAUDE_PROJECT_DIR="$SBX/wt"
assert_eq "0||" "$(status)|$(out)|$(err)" "open with GitHub slow to answer: exit 0, nothing printed"
assert_eq yes "$(called 'gh issue view' && echo yes || echo no)" "returned while GitHub was still being asked"
assert_eq 0 "$(calls | grep -c '^herdr-app do ')" "so the session's start is not held up"
: > "$SBX/case/go"
assert_eq yes "$(called 'herdr-app do pane.swap' && echo yes || echo no)" "and the pane opens once GitHub answers"

for where in main unlinked; do
  placed
  hook "$SBX/$where" HC_TERMINAL_ID=t-s CLAUDE_PROJECT_DIR="$SBX/$where"
  assert_eq "0|||0" "$(status)|$(out)|$(err)|$(calls | wc -l | tr -d ' ')" \
    "a session in the $where checkout: exit 0, nothing printed, nothing asked"
done
placed
hook "$SBX/wt" CLAUDE_PROJECT_DIR="$SBX/wt"
assert_eq "0|||0" "$(status)|$(out)|$(err)|$(calls | wc -l | tr -d ' ')" \
  "a session outside Herdr: exit 0, nothing printed, nothing asked"
placed
says "$(issue OPEN "No criteria here.")"
hook "$SBX/wt" HC_TERMINAL_ID=t-s CLAUDE_PROJECT_DIR="$SBX/wt"
assert_eq "0||" "$(status)|$(out)|$(err)" "a session whose issue has no criteria: exit 0, nothing printed"
called 'gh issue view'
command sleep 1
assert_eq 0 "$(calls | grep -c '^herdr-app do ')" "and nothing opened"
placed
hook "$SBX/wt" HC_TERMINAL_ID=t-s CLAUDE_PROJECT_DIR="$SBX/wt/missing"
assert_eq "0||" "$(status)|$(out)|$(err)" "a project folder that is not there: exit 0, nothing printed"

# Every session runs it: the plugin's hooks give it to SessionStart.
hooks="$ROOT_DIR/hooks/hooks.json"
assert_eq '"${CLAUDE_PLUGIN_ROOT}"/bin/issue-progress open' \
  "$(jq -r '.hooks.SessionStart[].hooks[] | select(.type == "command") | .command' "$hooks")" "the hook runs open"

# The plugin's skill has the agent name a criterion before beginning it, beside the ticking.
skill="$ROOT_DIR/skills/issue-progress/SKILL.md"
assert_eq yes "$(grep -q 'issue-progress on' "$skill" && echo yes || echo no)" \
  "the skill has the agent name the criterion it begins"

done_testing
