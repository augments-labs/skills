# Checks for project skills

A project skill that guards against a repo's recurring failure is only as
good as its check script. These patterns make a check pass when it should
fail.

## Shell patterns that pass silently

- `exit 1` inside `cmd | while read ...; do ...; done` exits the pipe's
  subshell, not the script. Collect failures in a file or use
  `while ...; done < <(cmd)` and test a counter after the loop.
- A glob that matches nothing stays literal (`migrations/*.sql`), so the
  loop runs once on a file that does not exist. Set `shopt -s nullglob`, or
  check `[ -e "$f" ]`.
- `grep -q pattern file || echo FAIL` prints but still exits 0. Track a
  failure flag and `exit 1` at the end.
- A pattern written against the last incident's file name or path misses
  the next one. Match the content shape, in every directory that holds such
  files (plugins, packages, services), found with `find`, not a fixed list.
- `set -e` does not stop on a failing command inside `if`, `&&`, `||`, or a
  pipe without `pipefail`. Do not rely on it to report a finding.
- Running from a subdirectory changes relative paths. `cd` to the repo root
  first (`git rev-parse --show-toplevel`).

## Output and exit codes

- One line per finding: `FAIL: {{path}}: {{what is wrong}}`, so the agent can
  go straight to the file.
- Exit 0 when nothing failed, 1 when anything failed, 2 for bad arguments.
- Runs with no arguments from the repo root and needs no network.

## Calibrating

Run this once per failure shape. It proves the check catches the shape and
does not flag the clean repo.

```bash
set -u
root=$(git rev-parse --show-toplevel)
check=.agents/skills/{{skill}}/scripts/check.sh
scratch=$(mktemp -d)
cp -R "$root/." "$scratch"
(cd "$scratch" && bash "$check") || { echo "clean repo fails"; exit 1; }
# Plant one failure shape under a new name, for example:
# printf 'ALTER TABLE t ADD COLUMN c int;\n' > "$scratch/{{dir}}/0099_new.up.sql"
if (cd "$scratch" && bash "$check"); then echo "check missed the planted failure"; fi
rm -rf "$scratch"
```

Plant each shape separately, in each directory it can appear in, and once
as a near miss that should pass (the right line in the right place).
