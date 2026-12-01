# In-progress skills

This folder is where a new skill lives while you draft it and measure it. A
draft stays here until its evals show a real gain over working without it. Then
you promote it into a pack, or you abandon it. Nothing in this folder reaches
your install.

## What keeps this folder out of installs

- `scripts/sync-plugins.sh` skips `skills/in-progress/`, so no bundle under
  `plugins/` contains a draft.
- `scripts/validate.sh --strict` does not hold drafts to the size and
  description limits, so you can iterate freely. It still fails if a draft names
  a path under `skills/in-progress/` or `skills/deprecated/`, or names another
  skill that is not promoted, because those links would break once the draft
  ships.

## Drafting a skill

1. Branch from `dev` and create `skills/in-progress/<name>/SKILL.md`. Pick a
   kebab-case activity name, such as `debugging` or `finishing-a-branch`.
2. Write the eval cases in `evals/<pack>/<name>/`: `evals.json` for the
   behavior cases and controls, `files/` for the fixtures they start from, and
   `queries.json` for the triggering queries.
3. Run the evals against the draft. The eval harness looks for a skill under
   `skills/<pack>/<name>/` first and then under `skills/in-progress/<name>/`,
   so you can measure a draft without promoting it. Use `--dry-run` to check
   the setup before you spend a live run.

## Promoting a skill

When the draft beats `none` on current models and passes the controls:

1. Move it with `git mv skills/in-progress/<name> skills/<pack>/<name>` and
   commit. `evals/bin/report` refuses a skill with uncommitted changes.
2. Run `evals/bin/report` on your eval workspace to write
   `evals/results/<pack>/<name>.json` and refresh the README scoreboard.
3. Add the skill to the docs and the README tables, then run
   `bash scripts/sync-plugins.sh`, `bash scripts/validate.sh --strict`, and
   `bash evals/bin/check` before you open a PR into `dev`.

## Abandoning a skill

When the draft shows no real gain over `none`, do not leave it here. First land
the exact draft and eval cases you tested on `dev` in their own PR, so a commit
keeps them. Then, in a follow-up PR, remove them and record the results in
`docs/reference/abandoned-skills.md`, with the commit that holds the tested
files. `CONTRIBUTING.md` lists what that entry covers.
