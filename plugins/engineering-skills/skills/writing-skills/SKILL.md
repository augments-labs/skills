---
name: writing-skills
description: "Writes and repairs agent skills (a folder with a SKILL.md) so they load, trigger on the right requests, and change what an agent does. Use it for any work on a skill's files, before the first read or edit: creating a skill, changing its frontmatter, description, sections, references/, scripts/, or assets/, trimming or splitting it, finding out why a skill is broken, never loads or triggers, or is missing from a tool's skill list, or turning a runbook or a repo's recurring failures into a project skill. A skill about any topic, such as migrations or deploys, is still a skill to work on, not that task to do. Skip a typo or one-word fix inside a skill, following a skill, doing the task it describes, and docs that are not skills, such as a README or a plain runbook."
---

# Writing skills

A skill is a folder holding `SKILL.md`: frontmatter an agent reads to decide
whether to load it, and a body it follows once loaded, plus optional
`scripts/`, `references/`, and `assets/`. Write only what changes what an
agent does.

## When to use

- Creating a skill, or editing, trimming, or repairing one: its
  frontmatter, description, sections, or support files.
- Turning a runbook, incident notes, or review comments into a project
  skill.
- For a typo or a one-line wording fix in a body, make the edit and stop.
- **Skip** following a skill or doing the task it describes, and docs that
  are not skills.

## Available scripts

- `scripts/check-skill.sh`: checks a skill directory against the format and
  prints one `FAIL:` or `WARN:` line per problem. Run
  `bash scripts/check-skill.sh --help` for what it checks.

## Step 1: Make the frontmatter load

A loader that cannot parse the frontmatter drops the skill without an error,
so a skill that "never triggers" may simply never load. Fix loading before
rewording anything.

- `name`: lowercase letters, digits, and single hyphens, at most 64
  characters, and exactly the directory's name.
- `description`: 1 to 1,024 characters, wrapped in double quotes. Unquoted,
  a `: ` or ` #` anywhere in it, continuation lines included, or a leading
  `*`, `&`, `[`, `{`, `!`, `|`, `>`, `%`, `@`, or backtick, makes the YAML
  invalid or cuts the text.
- Other top-level keys: only `license`, `compatibility`, `metadata`, and
  `allowed-tools`, and only when needed.

## Step 2: Write a description that triggers

An agent sees only the name and description until it loads the skill, and
decides by matching them against the request in front of it.

1. Say what the skill does in one sentence, then when to use it.
2. Name the situations as people report them: symptoms, alert names, error
   text, and plain requests. Most requests describe a symptom and never name
   the procedure, so a procedure name or team codename alone misses them.
3. Err toward listing more contexts, then end with `Skip` and the nearest
   look-alike requests the skill must not take.
4. Do not summarize the steps. An agent that thinks it knows the steps from
   the description may never open the body.
5. Before you finish, write five requests that need the skill, at least
   three that never name it, and three near misses. Each request that needs
   the skill must match a situation in the description; no near miss may.

## Step 3: Write a body agents follow

1. Write instructions in the order the agent acts: numbered steps, each
   outcome as "If X, do Y". An agent can obey an instruction; it cannot obey
   a fact or a history.
2. Add what the agent would get wrong without you; cut what it already
   knows. Give one default, not a menu of options.
3. Keep every hard stop and destructive-action guard in `SKILL.md`, whole:
   its trigger, its action, and its numbers (thresholds, time windows,
   versions). Agents rarely open a support file at the moment a guard
   matters.
4. Put environment-specific traps in a `## Gotchas` section; they are the
   lines most worth their space.
5. Aim for 80 to 200 lines. Cut background, history, rationale, FAQ answers
   that repeat a step, and optional courtesies before you cut a step.

## Step 4: Trim without losing guards

1. Before cutting, list every guard in the original. Search for `never`,
   `don't`, `do not`, `stop`, `must`, `only`, `until`, `at once`, and
   `instead`, and read the prose around each hit; the buried ones matter
   most.
2. Cut or move everything else first. Move lookup material (history,
   glossary, long examples, tables) to `references/` only if an agent still
   needs it.
3. After cutting, check the list against the new `SKILL.md`, guard by guard,
   and restore any that went missing or lost its numbers.

## Step 5: Give a project skill a check that can fail

When incidents, postmortems, or review comments become a project skill with
a check script:

1. List every shape the failure has taken: each directory, each statement
   or file pattern, and each near miss, such as a required line present but
   in the wrong place.
2. Make the check cover every matching directory in the repo, not only the
   files from the last incident or the current diff.
3. In a scratch copy of the repo, plant each shape under a new name and
   watch the check exit non-zero naming the file. Then watch it exit 0 on
   the clean repo, and delete the scratch copy. A check you never saw fail
   proves nothing.
4. In the skill body, state the exact command to run the check and when.

Read `references/repo-verification-skills.md` before writing the check
script, for the shell patterns that pass silently and a calibration script.

## Step 6: Link support files and run the check

1. Put files the agent reads to decide in `references/`, files it fills in
   or copies in `assets/`, and code it runs in `scripts/`.
2. Name every support file from `SKILL.md` on a line that also says when to
   read or run it (`when`, `if`, `before`, `after`), with a path relative to
   the skill folder. A file `SKILL.md` never names is never read.
3. Keep support files one level deep: they do not point to other support
   files.
4. If you touched the frontmatter or a file path, run the checker on the
   skill directory, fix each `FAIL`, and run it again:

```bash
bash scripts/check-skill.sh path/to/skill
```

5. Re-read the description last. If it lists steps instead of what the
   skill does and when to use it, rewrite it.

## Gotchas

- A strict YAML loader rejects `description: Use when: X` and truncates
  `description: Fix issue #12` at the `#`. Quoting fixes both.
- A `name` that differs from its directory by one letter, such as a missing
  plural `s`, can keep the skill from loading.
- `SKILL.md` is case-sensitive; `skill.md` is not found on most systems.
- A guard moved to `references/` is a guard lost for an agent that never
  opens that file.
- A description written as a summary of the procedure triggers less often
  than one written as the situations it covers.
