---
name: issue-progress
description: Use when working through the acceptance criteria of a GitHub issue in a git worktree — before beginning each criterion and when one is proven. Name the criterion with `issue-progress on <n>` and tick it on the issue, so the progress pane above the session shows where the work is.
---

# Issue progress

In a Herdr tab, a pane above the session draws how far the worktree's issue is: its title and
summary, a "5/13 done" bar, whether the agent works, and every acceptance criterion ✓ or ○, the one
the agent is on marked ▸.

## The link

The pane follows the issue the worktree's branch is linked to, in git:

```sh
git config branch.<branch>.issue <n>
```

Set it where the worktree is made. A session started in the worktree afterwards gets the pane; one
already running does not.

## While you work

1. **Before you begin a criterion, name it**: `issue-progress on <its number in the list>`, 1 for
   the first checkbox under `## Acceptance criteria`. The pane marks it until it is ticked. What you
   name is kept in the worktree's git directory, never in the tree and never on GitHub. Name nothing
   and nothing is marked. It refuses a criterion that is ticked already (exit 1) or that the issue
   does not have (exit 2).
2. **Tick the criterion on the issue the moment its proof is in** — a test going green, a command
   answering as the criterion says — in its own write, never all at once at the end. Read the body
   (`gh issue view <n> --json body -q .body`), flip that one `- [ ]` to `- [x]`, and write it back
   (`gh issue edit <n> --body-file -`). The tick on GitHub is the checkpoint: the pane reads it
   there, and so does whoever continues if you stop.

## What the issue body needs

- A `## Acceptance criteria` heading with `- [ ]` checkboxes under it, up to the next heading. An
  issue without them gets no pane.
- The summary under the title is the first paragraph under `## What to build`; without that
  heading, the first paragraph of the body that is not a heading or a line starting `Touches:`. A
  list is no paragraph.
