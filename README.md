# herdr-issue-progress

![The progress pane above a Claude Code session working on issue #758: a bar at 5/13 done, five criteria ticked and the sixth marked "working on this"](https://github.com/user-attachments/assets/9c9a7a3f-c9d3-450f-9f2b-6fa135a963e4)

A Claude Code plugin that opens a **progress pane** above a session in Herdr:
when the session runs in a git worktree whose branch is linked to a GitHub issue with acceptance
criteria, a pane in the session's tab draws how far that issue is and which criterion the agent is
on.

```
 #651 ↗  Make the thing
 The pane says what its issue is about, from the first paragraph under What to build.
 ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━  4/13 done   ● working
 ↑ 3 criteria above
 ✓ The fourth criterion, ticked on the issue.
 ▸ The fifth, the one the agent named.
   working on this
 ○ The sixth, still open.
 ↓ 7 criteria below
```

## It ticks nothing

The plugin only shows. The pane reads the issue on GitHub and draws what is ticked there. Nothing
in the plugin ticks a criterion, and none of its commands writes to GitHub. The agent ticks: it edits
the issue's body itself, with `gh`, the moment a criterion is proven. So the pane is only as
current as the agent's ticks, and the state of the work lives on the issue, for the pane and for
whoever picks the work up next.

## Tell your agent to tick

The pane is made for issues such as the tickets `/to-tickets` from
[Matt Pocock's skills](https://github.com/mattpocock/skills) publishes: each has a
`## What to build` paragraph and `## Acceptance criteria` checkboxes, the body the pane reads. The
skills that then build a ticket, such as `/implement` and `/implement-spec`, tick no criterion.
They close the issue when the work is done, and until then the bar stays at nothing done.

The plugin's own skill asks the agent to tick, but Claude loads a skill only when it judges that
the skill fits, and a workflow that says step by step what to do leaves it little reason to. So put
it in your agent instructions, in a `CLAUDE.md`: the repo's, or your own `~/.claude/CLAUDE.md`:

```markdown
## Acceptance criteria on GitHub issues

When you work on a GitHub issue with an `## Acceptance criteria` list:

- Before you begin a criterion, run `issue-progress on <n>`, where n is its number in the list
  (1 for the first checkbox).
- The moment a criterion is proven (its test is green, or a command answers as the criterion
  says), tick it on the issue in a write of its own: read the body with
  `gh issue view <issue> --json body -q .body`, change that one `- [ ]` to `- [x]`, and write it
  back with `gh issue edit <issue> --body-file -`. Never tick them all at once at the end.
- The ticks on the issue are the state of the work: whoever continues reads them there.
```

## One session per ticket

The pane opens when a session starts in a worktree whose branch is linked to its issue. None of
those skills sets that link, and `/implement-spec` builds its tickets with subagents inside one
session, so no session starts in their worktrees and no pane opens. Give each ticket a session of
its own:

```sh
git worktree add -b issue-42 <folder> main
git config branch.issue-42.issue 42
```

Then start Claude in `<folder>`, in a Herdr tab, and run `/implement 42`.

## What it draws

- **The issue's number and title.** The number is drawn `#651 ↗`, orange and underlined. It is a
  link to the issue (OSC 8), which Herdr opens in the browser on a Cmd-click.
- **What the issue is about**: the first paragraph under `## What to build`, or, in a body without
  that heading, the first paragraph that is not a heading or a `Touches:` line (a line that starts
  with `Touches:`, such as one listing the files an issue touches). A list is no paragraph. At most
  three lines, the third cut with "…". Code is drawn bright, and the backticks and `**` are left
  out.
- **A bar with "5/13 done"** and the agent's status as `hc` has it: working, waiting for you, or idle.
  A closed issue says closed.
- **Every criterion in full**: ✓ ticked, ○ open, and the one the agent is on marked ▸ on a band,
  with "working on this" beneath it.

Ticks come from the issue, read again every fifteen seconds. The status and the mark are local and
are read every second. The pane paints only when something changed, over what stands, so it does
not flicker. A read GitHub drops keeps the last drawing, with a line saying so, so a pane is never
empty.

A list taller than the pane scrolls beneath the head. `↑ N criteria above` and `↓ N criteria below`
count what is out of view. The list stands at the criterion the agent named, with the one before it
above it. With none named it stands at the first open criterion, and at the top when every one is
ticked. The wheel, the arrow keys, and Page Up and Page Down move it. Where a person scrolled it, it
stays until the agent names another criterion. The pane echoes nothing it is sent and takes no
Ctrl-C. It closes when its session ends.

## How it opens

The plugin's `SessionStart` hook runs `issue-progress open` in every session. It prints nothing,
fails nothing and returns at once, so it never holds up a session's start. It opens a pane only:

- in a Herdr tab (`$HC_TERMINAL_ID` set, `herdr-app` on the PATH),
- in a linked worktree, not the main checkout,
- on a branch linked to an issue (`branch.<branch>.issue`), and
- for an issue whose body has acceptance criteria.

Anywhere else it does nothing. GitHub and Herdr take seconds, so a process of its own does the
rest. It splits the session's pane, names the new pane `progress`, and swaps it above the session.
It sizes the pane to its drawing, at most half the tab, once the tab is shown, and only that once:
a border a person moves afterwards stays theirs. Then it gives the keyboard back to the session.
There is one pane per issue: its terminal carries the label `<repo>.progress=<n>` (`<repo>` is the
main checkout's folder name), and a session that is resumed or cleared finds that pane rather than
opening a second. The pane runs on the session's PATH.

## Requirements

- Herdr, with `hc` and `herdr-app` on the PATH.
- `gh`, logged in, with access to the repo's issues.
- `jq` 1.7 or later. Apple's `/usr/bin/jq` (1.7.1) works.
- `bash` 3.2 or later. macOS's `/bin/bash` works.
- git, with the work done in worktrees.
- macOS for the part of the tests that runs the pane in a terminal `script(1)` makes. Elsewhere
  that part stands down and the rest runs.

## Install

In a terminal:

```sh
claude plugin install herdr-issue-progress --marketplace inlet/herdr-issue-progress
```

That adds this repo as a plugin marketplace in your user settings and installs the plugin at user
scope, so it is there in every session. Or, inside Claude Code:

```
/plugin marketplace add inlet/herdr-issue-progress
/plugin install herdr-issue-progress@herdr-issue-progress
```

User scope is safe: the hook does nothing outside a Herdr tab, nothing in a main checkout, and
nothing in a worktree whose branch is not linked to an issue with acceptance criteria. Only a
session that meets [the contract below](#the-contract-a-project-meets) gets a pane.

To try it without installing: `claude --plugin-dir /path/to/herdr-issue-progress`.

### For a team repo

To have everyone who opens a repo in Claude Code offered the plugin, add it to that repo's
`.claude/settings.json` and commit the file:

```json
{
  "extraKnownMarketplaces": {
    "herdr-issue-progress": {
      "source": {
        "source": "github",
        "repo": "inlet/herdr-issue-progress"
      }
    }
  },
  "enabledPlugins": {
    "herdr-issue-progress@herdr-issue-progress": true
  }
}
```

### What an agent gets

With the plugin enabled, Claude Code puts its `bin/` on the Bash tool's PATH, so an agent runs
`issue-progress on 3` by its bare name. The plugin's `issue-progress` skill tells the agent when,
and to tick each criterion on the issue. Claude does not always load it, so
[tell your agent to tick](#tell-your-agent-to-tick) in its instructions as well.

## The contract a project meets

1. **The link.** A worktree's branch is linked to its issue in git:

   ```sh
   git config branch.<branch>.issue <n>
   ```

   Set it where the worktree is made. A session started in the worktree afterwards gets the pane.

2. **The issue's body.** The criteria are the checkboxes under an `## Acceptance criteria` heading
   (any level, any case), up to the next heading:

   ```markdown
   ## What to build

   One paragraph that says what the issue asks for. It becomes the pane's summary.

   ## Acceptance criteria

   - [x] A criterion that is proven and ticked.
   - [ ] A criterion that is still open. It may go on
         over the following lines until a blank line, a bullet or a heading.
   ```

   An issue without criteria gets no pane. A body written in GitHub's editor, with CR LF line ends,
   reads the same.

3. **The agent.** Before it begins a criterion, it names it by its number in the list:

   ```sh
   issue-progress on 5
   ```

   That exits 0 once named, 1 when that criterion is ticked already or the branch is linked to no
   issue, and 2 when the issue has no such criterion or GitHub cannot be read. The agent ticks the
   criterion on GitHub itself the moment its proof is in; the plugin does not, see
   [Tell your agent to tick](#tell-your-agent-to-tick). The tick is the checkpoint: the pane reads
   it, and the mark lapses with it. A session that names nothing has nothing marked; nothing
   guesses.

## Where the state lives

What the pane keeps is in the worktree's own git directory (`git rev-parse --absolute-git-dir`),
under `progress/`: never in the tree, never committed, never on GitHub, and gone with the worktree.

| File                  | What it holds                                                                        |
| --------------------- | ------------------------------------------------------------------------------------ |
| `progress/on`         | The criterion the agent named, by number and text, so a criterion moved down keeps its mark and one rewritten drops it. |
| `progress/issue.json` | The last read of the issue, so a new pane draws at once.                             |
| `progress/due.json`   | The sizing left for when the pane's tab is first shown.                              |

The link is `branch.<branch>.issue` in the repo's git config, and the pane's terminal carries the
label `<repo>.progress=<n>`.

## The command

```
issue-progress open                                 what the hook runs
issue-progress place <issue> <terminal>             opens the pane above a terminal (open starts it)
issue-progress draw <issue> <terminal> [<folder>]   the loop the pane runs
issue-progress on <criterion>                       the agent names the criterion it begins
```

Exit 0 when done, 1 when nothing was done and it says why, and 2 on bad usage or a failed read or
command.

## Tests

```sh
tests/run.sh            # every *-test.sh in tests/
tests/run.sh progress   # the ones whose filename contains "progress"
```

They take a minute or two and need no network: `gh`, `hc` and `herdr-app` are stubs
(`tests/lib.sh`), and so is `sleep` in the pane's loop. The part that runs the pane in a terminal
`script(1)` makes runs on a Mac only. Elsewhere it stands down, and the runner's last line names
the file among those that ran in part. CI (`.github/workflows/tests.yml`) runs them on Linux on
every push to `main` and every pull request.

## License

MIT. See [LICENSE](LICENSE).
