# Deprecated skills

This folder keeps skills that shipped in a release and were later retired. You
can read what a retired skill said and why it was taken out, but nothing in this
folder reaches your install. No skills are retired yet, so the folder holds only
this page.

## Deprecated or abandoned

A skill lands here only if it was promoted and shipped in at least one release.
A draft that never beat the no-skill baseline was abandoned, not deprecated. Its
results are recorded in `docs/reference/abandoned-skills.md`, and its files live
only in git history.

## What keeps this folder out of installs

- `scripts/sync-plugins.sh` skips `skills/deprecated/`, so no bundle under
  `plugins/` contains a retired skill.
- `scripts/validate.sh --strict` does not check retired skills against the size
  and description limits, and it fails if a promoted skill links to a file in
  this folder.
- The eval harness looks for skills only under `skills/<pack>/` and
  `skills/in-progress/`, so it cannot run a retired skill.

## When to retire a skill

Retire a skill when it no longer earns its place, for example when:

- fresh `skill` vs `none` evals on current models show no real gain,
- a deterministic hook now enforces what the skill asked for, or
- another skill covers the same work better.

Removing a skill changes what your users get, so treat it as a breaking change.

## How to retire a skill

1. Branch from `dev`, then move the skill with
   `git mv skills/<pack>/<name> skills/deprecated/<name>`.
2. Delete `evals/results/<pack>/<name>.json` and the cases in
   `evals/<pack>/<name>/`. Git history keeps both. Then run
   `evals/bin/report --scoreboard` so the README scoreboard drops the row.
3. Remove the skill from the docs, the README tables
   (`bash scripts/validate.sh --table`), and any other skill that names it.
4. Add a short section for the skill to this page: its pack, the releases that
   shipped it, why you retired it, and the commit that holds its last eval
   record.
5. Add an entry under `## [Unreleased]` in `CHANGELOG.md` that says the skill
   was removed and what to use instead.
6. Run `bash scripts/sync-plugins.sh`, `bash scripts/validate.sh --strict`, and
   `bash evals/bin/check`, then open a PR into `dev`.

## Bringing a skill back

To bring a retired skill back, move it to `skills/in-progress/<name>/`, restore
its eval cases from git history, and promote it the usual way with a new, passing
eval record.
