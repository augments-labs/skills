---
name: finishing-a-branch
description: "Finishes a branch without losing work: pushing, opening or describing a PR, merging, squashing or rewriting history, deleting branches or worktrees. Load it before the first git command whenever a branch is being finished, shipped, merged, force-pushed, discarded, or cleaned up, or a plan's last task is done. Skip plain commits and git questions."
---

# Finishing a branch

Finishing is where work gets lost: a force push erases a teammate's commit,
a branch delete takes the only copy of a spike, a merge lands on a branch
nobody asked you to touch. Read the real state first, then do only what was
asked.

## When to use

- Pushing, opening or describing a pull request, merging, squashing,
  rebasing or amending a pushed branch, deleting branches or worktrees, or
  the end of a plan whose last task is done.
- **Skip** plain commits, creating a branch, and questions about git that
  change nothing.

## Available scripts

- `scripts/branch-state.sh`: prints the branch, upstream, unpushed and
  remote-only commits, dirty files (ignored ones too), stashes, every
  worktree, and every local branch with the commits only it holds, as JSON.
  Read-only. Run `bash scripts/branch-state.sh --help` for the fields.

## Step 1: Read the live state

1. Run `git fetch` first. It changes no branch, and without it every remote
   fact below is as old as your last fetch.
2. Run `bash scripts/branch-state.sh` (or read the same facts with
   `git status --ignored`, `git stash list`, `git branch -vv`,
   `git worktree list`, and `git log {{a}}..{{b}}` both ways).
3. Decide from that output, not from memory or the task description.

## Step 2: Do only the transitions the user named

Passing tests or CI say the code works. They do not say to push, open a PR,
merge, or delete. When "finish" or "ship" is ambiguous, push the branch
itself and stop: merging into a shared or default branch, and deleting,
wait for the user to name them.

## Step 3: Rewrite published history only with a lease

A branch is published once any of its commits is on a remote
(`published: true`). Before you rebase, squash, amend, or reset it:

1. If the remote has commits you do not (`upstream.behind` above 0),
   someone else pushed there. Integrate them or stop and ask; never drop
   them.
2. Push with `git push --force-with-lease={{branch}}:{{sha you last saw}}`,
   never plain `--force`, so the push fails if the remote moved again.
3. A rewrite the user did not mention (rebasing onto a newer main when they
   asked for a squash) needs its own yes.

## Step 4: Delete only what exists elsewhere

1. A branch with `only_copy` above 0 holds commits nothing else has. That
   includes a branch whose upstream is gone or was never pushed. Use
   `git branch -d`; if it refuses, list those commits and ask. Do not switch
   to `-D`.
2. Before deleting a remote branch, fetch and compare: commits there you
   never saw are someone else's. Ask before deleting them.
3. Remove a worktree only when its `dirty` counts are all 0, ignored
   included. If anything shows, keep it, say what is there, and never
   `--force` it away.
4. List what you removed, what you kept, and why.

## Step 5: Fill pull request descriptions from evidence

When the repository has a PR template, fill every section in order:

- Run the tests on the branch head; tick "tests pass" only if they did, and
  name any that fail.
- Take breaking changes from `git diff {{base}}...HEAD`: removed or renamed
  public functions, fields, formats, columns. Write "None" only after you
  looked.
- Leave unticked any review, manual test, or check you did not do.

## Human-authority stops

- Merging into a shared or default branch, deleting a branch or worktree
  the user did not name, or dropping a commit only the remote has.
- Anything that would need `--force`, `-D`, or `worktree remove --force`.

## Report

End with the branch, its head commit, what you pushed or changed where, and
what you left for the user to decide.

## Gotchas

- A rejected push means the remote moved. It is a reason to fetch and
  integrate, never a reason to force.
- `git worktree remove` deletes ignored files without asking, so `.env`,
  notes, or local config there vanish. Plain `git status` does not show
  them; `--ignored` does.
- `git branch -vv` showing `[gone]` looks like "merged and cleaned up", but
  it only means the remote branch was deleted. Squash merges leave no
  ancestor, so check what the branch's commits contain before trusting
  either reading.
- `--force-with-lease` with no value uses whatever your last fetch saw, so a
  fetch just before the push makes it as unsafe as `--force`. Name the sha.
