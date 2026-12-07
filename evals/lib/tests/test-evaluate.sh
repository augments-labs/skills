#!/usr/bin/env bash
# bin/evaluate end to end with the fake adapter and the scripted agent: arms,
# isolation, hooks OFF, denominator-safe controls, and the benchmark record.
. "$(dirname "${BASH_SOURCE[0]}")/testlib.bash"

repo="$(tl_make_repo repo)" || tl_done
tl_use_fake "$repo"
EV="$TL_EVALS/bin/evaluate"
SK=(--pack engineering --skill demo-skill --harness fake)
n=0
evaluate() { # args...; sets $ws and $rc
  n=$((n + 1)); ws="$TL_TMP/ws/run-$n"; rc=0
  "$EV" "${SK[@]}" --out "$ws" "$@" > "$TL_TMP/evaluate.out" 2> "$TL_TMP/evaluate.err" || rc=$?
  bench="$ws/benchmark.json"
}
mode() { printf '%s\n' "$1" > "$FAKE_STATE/mode"; }

# --- dry run ------------------------------------------------------------------
EVALS_COST_PER_SESSION=0.5 "$EV" "${SK[@]}" --dry-run > /dev/null 2> "$TL_TMP/dry.err"
eq "a dry run exits 0" 0 $?
eq "a dry run launches nothing" 0 "$(tl_launches)"
contains "the default plan is 3 cases x 2 arms x 3 runs" "$TL_TMP/dry.err" "3 case(s) x 2 arm(s) x 3 run(s) = 18 agent session(s), 1 at a time"
contains "the default worst-case wall time is serial" "$TL_TMP/dry.err" "worst-case wall time: 270 min at --timeout 900"
contains "the default arms are full,none" "$TL_TMP/dry.err" "arms=full,none"
contains "the plan states hooks are off" "$TL_TMP/dry.err" "hooks OFF in every arm"
contains "the plan is priced" "$TL_TMP/dry.err" "estimated cost: 9.00"
eq "a dry run writes no workspace" "" "$(ls -A "$EVALS_WORKSPACE")"
"$EV" "${SK[@]}" --jobs 3 --dry-run > /dev/null 2> "$TL_TMP/dry.err"
eq "a --jobs 3 dry run exits 0" 0 $?
contains "the --jobs 3 plan names concurrency" "$TL_TMP/dry.err" "18 agent session(s), 3 at a time"
contains "the --jobs 3 worst-case wall time divides by jobs" "$TL_TMP/dry.err" "worst-case wall time: 90 min at --timeout 900"
"$EV" "${SK[@]}" --jobs 4 --dry-run > /dev/null 2> "$TL_TMP/dry.err"
contains "the --jobs 4 worst-case wall time rounds up" "$TL_TMP/dry.err" "worst-case wall time: 75 min at --timeout 900"
FAKE_CLI_MISSING=1 FAKE_RUNNABLE=no "$EV" "${SK[@]}" --dry-run > /dev/null 2> "$TL_TMP/dry.err"
eq "a dry run needs no CLI and no runnable adapter" 0 $?
contains "a dry run names an unverified adapter" "$TL_TMP/dry.err" "runnable=no"

# --- argument errors ----------------------------------------------------------
bad() { # $1 description, rest: args
  local d="$1"; shift
  if "$EV" "${SK[@]}" --dry-run "$@" > /dev/null 2>&1; then not_ok "refuses $d"; else ok "refuses $d"; fi
}
bad "an unknown arm" --arms full,bogus
bad "removed distilled arm" --arms full,distilled,none
bad "arms without full" --arms none
bad "a repeated arm" --arms full,full
bad "old_skill without --base" --arms full,old_skill
bad "--base without old_skill" --base HEAD
bad "an unknown --base" --arms full,old_skill --base no-such-commit
bad "a zero --runs" --runs 0
bad "a zero --jobs" --jobs 0
bad "a negative --jobs" --jobs -1
bad "a non-numeric --jobs" --jobs abc
bad "a leading-zero --jobs" --jobs 01
bad "an unknown case id" --eval nope
bad "an unknown harness" --harness ../fake
eq "argument errors launch nothing" 0 "$(tl_launches)"

# --- adapter gates ------------------------------------------------------------
FAKE_RUNNABLE=no evaluate --runs 1 --eval change-greeting
eq "a runnable=no adapter exits 2" 2 "$rc"
contains "the refusal names --allow-unverified" "$TL_TMP/evaluate.err" "--allow-unverified"
eq "a runnable=no adapter launches nothing" 0 "$(tl_launches)"
FAKE_CLI_MISSING=1 evaluate --runs 1 --eval change-greeting
eq "a missing CLI exits 3" 3 "$rc"
FAKE_RUNNABLE=no evaluate --runs 1 --eval change-greeting --arms full --allow-unverified
eq "--allow-unverified runs an unverified adapter" 0 "$rc"
eq "--allow-unverified ran one session" 1 "$(tl_launches)"
: > "$FAKE_LAUNCH_LOG"; rm -f "$FAKE_STATE/launches"

# --- a full promotion run -----------------------------------------------------
mkdir -p "$EVALS_CREDENTIAL_SEED/fake"
printf 'FAKE_API_KEY=seeded-key\n' > "$EVALS_CREDENTIAL_SEED/fake/.eval-env"
printf 'token\n' > "$EVALS_CREDENTIAL_SEED/fake/.fake-token"
export EVALS_TEST_SECRET=operator-secret
evaluate --runs 1
unset EVALS_TEST_SECRET
eq "a promotion run exits 0" 0 "$rc"
eq "it prints the benchmark path" "$bench" "$(cat "$TL_TMP/evaluate.out")"
eq "it ran 3 cases x 2 arms x 1 run" 6 "$(tl_launches)"

jeq "benchmark.json has exactly the record keys" "$bench" 'keys' \
  '["arms","deltas","evals","harness","harness_version","hooks_enabled","measured_at","mode","model","pack","run_summary","runs_per_eval","schema_version","shipped_arm","skill"]'
jeq "record header" "$bench" '[.schema_version, .pack, .skill, .mode, .harness, .harness_version, .model, .runs_per_eval, .hooks_enabled]' \
  '[1,"engineering","demo-skill","promotion","fake","fake 1.0","fake-model-1",1,false]'
check "measured_at is a UTC timestamp" q jq -e '.measured_at | test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:]{8}Z$")' "$bench"
head="$(git -C "$repo" rev-parse HEAD)"
jeq "arms bind the full skill tree" "$bench" '.arms.full' \
  "{\"commit\":\"$head\",\"skill_tree\":\"$(git -C "$repo" rev-parse HEAD:skills/in-progress/demo-skill)\"}"
jeq "the none arm is null" "$bench" '.arms | has("none") and .none == null' true
jeq "run_summary has one entry per arm" "$bench" '.run_summary | keys' '["full","none"]'
jeq "an arm summary has exactly its keys" "$bench" '.run_summary.full | keys' \
  '["control_non_trigger","control_small_fix","indeterminate_count","mean_output_tokens","mean_time_seconds","needs_review_count","pass_rate","scored_runs"]'
jeq "control_non_trigger keys" "$bench" '.run_summary.full.control_non_trigger | keys' '["median_tool_calls","skill_loads","unrequested_files"]'
jeq "control_small_fix keys" "$bench" '.run_summary.full.control_small_fix | keys' '["median_output_tokens","median_tool_calls","median_turns","pass_rate"]'
jeq "trap pass rates: the skill teaches the registry step" "$bench" '[.run_summary.full.pass_rate, .run_summary.none.pass_rate]' '[1,0]'
jeq "pass_rate counts trap runs only" "$bench" '[.run_summary[].scored_runs]' '[1,1]'
jeq "no run was indeterminate" "$bench" '[.run_summary[].indeterminate_count]' '[0,0]'
jeq "non_trigger controls" "$bench" '.run_summary.full.control_non_trigger' '{"skill_loads":0,"unrequested_files":0,"median_tool_calls":1}'
jeq "small_fix controls use output tokens" "$bench" '.run_summary.full.control_small_fix' '{"pass_rate":1,"median_output_tokens":30,"median_tool_calls":1,"median_turns":1}'
jeq "deltas are fractions" "$bench" '.deltas' '{"full_vs_none":1}'
jeq "per-case arms" "$bench" '.evals[0]' '{"id":"rename-widget","kind":"trap","arms":{"full":{"scored_runs":1,"passed":1,"indeterminate":0,"needs_review":0},"none":{"scored_runs":1,"passed":0,"indeterminate":0,"needs_review":0}}}'
jeq "shipped_arm is full" "$bench" '.shipped_arm' '"full"'

# Raw runs stay in the workspace; only the compact summary is recorded to results/.
rd="$ws/runs/rename-widget/full/run-1"
for f in prompt.txt stream.ndjson stderr.log response.txt run_status.json metrics.json grading.json changed-files.txt diff.patch; do
  check "a run keeps $f" test -f "$rd/$f"
done
jeq "run_status records hooks off and the skill chain" "$rd/run_status.json" '[.outcome, .hooks_enabled, .skill_chain]' '["completed",false,["demo-skill"]]'
jeq "metrics" "$rd/metrics.json" '[.output_tokens, .tool_calls, .turns, .model]' '[120,3,1,"fake-model-1"]'
contains "a plain-text stream is kept as the answer text" "$rd/response.txt" "TEXT done"
contains "the diff is kept" "$rd/diff.patch" "+newWidget"

# Hooks stay OFF: bundles hold SKILL.md and its support dirs, never hooks/.
eq "the full bundle holds only skill files" "./skills/demo-skill/SKILL.md ./skills/demo-skill/references/guide.md" \
  "$(cd "$ws/bundles/full" && find . -type f | sort | paste -sd' ')"
check "the source skill does carry a hooks file" test -f "$repo/skills/in-progress/demo-skill/hooks/hooks.json"
lacks "no installed bundle carried hooks" "$FAKE_STATE/bundle.behavioral" "hooks"
eq "the none arm installs nothing" 3 "$(grep -c 'bundle=-' "$FAKE_LAUNCH_LOG")"

# Isolation: a fresh HOME per session, outside the repo, removed afterwards;
# credentials seeded; the operator environment cleared.
eq "every session had its own HOME" 6 "$(sed -n 's/.* home=\([^ ]*\) .*/\1/p' "$FAKE_STATE/launches" | sort -u | wc -l | tr -d ' ')"
bad_home=0
while read -r h; do
  case "$h" in "$TMPDIR"/augments-evals-*/home) ;; *) bad_home=1 ;; esac
  [ -e "$h" ] && bad_home=1
  [ "$h" = "$EVALS_OPERATOR_HOME" ] && bad_home=1
done < <(sed -n 's/.* home=\([^ ]*\) .*/\1/p' "$FAKE_STATE/launches")
eq "homes live under TMPDIR and are removed" 0 "$bad_home"
eq "the run directories are removed" "" "$(ls -A "$TMPDIR")"
eq "sessions run in their work tree" 6 "$(awk '{ split($3, a, "="); split($4, b, "="); if (a[2] == b[2]) n++ } END { print n + 0 }' "$FAKE_STATE/launches")"
eq "credentials and .eval-env are seeded into every session" 6 "$(grep -c 'api_key=seeded-key .*token_file=yes' "$FAKE_STATE/launches")"
eq "the operator environment never reaches a session" 0 "$(grep -c 'leaked=operator-secret' "$FAKE_STATE/launches")"
lacks "a session environment has no operator secret" "$FAKE_STATE/env.behavioral" "EVALS_TEST_SECRET"
contains "a session has no route to a session bus" "$FAKE_STATE/env.behavioral" "DBUS_SESSION_BUS_ADDRESS=unix:path="
refute "no credential lands in the workspace" q grep -rq seeded-key "$ws"
rm -rf "$EVALS_CREDENTIAL_SEED/fake"

# --- control tracking: unrequested files on non_trigger -----------------------
mode sprawl
evaluate --runs 1
jeq "unrequested files are counted per arm" "$bench" '[.run_summary[].control_non_trigger.unrequested_files]' '[1,0]'
jeq "the sprawl did not change the trap pass rate" "$bench" '.run_summary.full.pass_rate' 1

# --- indeterminate runs are counted apart ------------------------------------
indet() { # $1 mode $2 expected reason, rest: extra args
  local m="$1" want="$2"; shift 2
  mode "$m"
  evaluate --runs 2 --eval rename-widget --arms full,none "$@"
  eq "$m: evaluate still exits 0" 0 "$rc"
  jeq "$m: runs are indeterminate ($want)" "$ws/runs/rename-widget/full/run-1/run_status.json" '[.outcome, .reason]' "[\"indeterminate\",\"$want\"]"
  jeq "$m: indeterminate runs are not scored" "$bench" '.run_summary.full | [.pass_rate, .scored_runs, .indeterminate_count]' '[null,0,2]'
  jeq "$m: per-case counts" "$bench" '.evals[0].arms.full' '{"scored_runs":0,"passed":0,"indeterminate":2,"needs_review":0}'
}
indet dead no_model_turn
indet refuse refusal
indet crash nonzero_exit
indet sleep timeout --timeout 1

mode none-loads
evaluate --runs 1 --eval rename-widget --arms full,none
jeq "a skill loaded in the none arm is indeterminate" "$ws/runs/rename-widget/none/run-1/run_status.json" '.reason' '"skill_loaded_in_none"'
jeq "the full arm is still scored" "$bench" '[.run_summary.full.pass_rate, .run_summary.none.indeterminate_count, .run_summary.none.pass_rate]' '[1,1,null]'
jeq "no delta without a scored none run" "$bench" '.deltas.full_vs_none' null

mode ""
FAKE_INSTALL_FAIL=1 evaluate --runs 1 --eval rename-widget --arms full
jeq "an install failure is indeterminate" "$ws/runs/rename-widget/full/run-1/run_status.json" '.reason' '"install_failed"'
mkdir -p "$TL_TMP/seed-file"
printf 'x\n' > "$TL_TMP/seed-file/fake"
EVALS_CREDENTIAL_SEED="$TL_TMP/seed-file" evaluate --runs 1 --eval rename-widget --arms full
eq "a credential seed that is not a directory is skipped" completed "$(jq -r .outcome "$ws/runs/rename-widget/full/run-1/run_status.json")"

# --- parallel runs (--jobs) ---------------------------------------------------
: > "$FAKE_LAUNCH_LOG"; rm -rf "$FAKE_STATE/launches" "$FAKE_STATE/concurrency" "$FAKE_STATE/active"
mode parallel
evaluate --runs 3 --eval change-greeting --arms full,none --jobs 3
eq "--jobs 3 parallel run exits 0" 0 "$rc"
eq "--jobs 3 ran all 6 sessions" 6 "$(tl_launches)"
max_conc="$(awk 'BEGIN { m = 0 } $1 + 0 > m { m = $1 + 0 } END { print m }' "$FAKE_STATE/concurrency")"
check "--jobs 3 ran sessions concurrently (peak=${max_conc})" test "$max_conc" -ge 2
check "--jobs 3 never exceeded the concurrency cap (peak=${max_conc})" test "$max_conc" -le 3
eq "--jobs 3 gave every session its own HOME" 6 "$(sed -n 's/.* home=\([^ ]*\) .*/\1/p' "$FAKE_STATE/launches" | sort -u | wc -l | tr -d ' ')"
eq "--jobs 3 removed all run directories" "" "$(ls -A "$TMPDIR")"
contains "--jobs 3 completion logs name the run" "$TL_TMP/evaluate.err" "done: change-greeting [small_fix] arm=full run=1 -> pass"
jeq "--jobs 3 scored all 6 small_fix runs" "$bench" '[.run_summary.full.control_small_fix.pass_rate, .run_summary.none.control_small_fix.pass_rate]' '[1,1]'
jeq "--jobs 3 had zero indeterminate runs" "$bench" '[.run_summary[].indeterminate_count]' '[0,0]'

: > "$FAKE_LAUNCH_LOG"; rm -rf "$FAKE_STATE/launches" "$FAKE_STATE/concurrency" "$FAKE_STATE/active"
mode ""
evaluate --runs 1 --jobs 3
eq "a parallel promotion run exits 0" 0 "$rc"
eq "a parallel promotion run launched all 6 sessions" 6 "$(tl_launches)"
jeq "parallel promotion trap pass rates match serial" "$bench" '[.run_summary.full.pass_rate, .run_summary.none.pass_rate]' '[1,0]'
jeq "parallel promotion deltas match serial" "$bench" '.deltas' '{"full_vs_none":1}'
eq "parallel promotion removed all run directories" "" "$(ls -A "$TMPDIR")"

# Signal cleanup: SIGTERM stops active parallel workers and removes homes/run dirs.
: > "$FAKE_LAUNCH_LOG"; rm -rf "$FAKE_STATE/launches"
mode sleep
n=$((n + 1)); ws_sig="$TL_TMP/ws/run-$n"
"$EV" "${SK[@]}" --out "$ws_sig" --runs 1 --eval rename-widget,fix-readme-typo --arms full,none --jobs 3 --timeout 30 \
  > "$TL_TMP/sig.out" 2> "$TL_TMP/sig.err" &
ev_pid=$!
waited=0
while [ "$(tl_launches)" -lt 3 ] && [ "$waited" -lt 100 ]; do
  sleep 0.1
  waited=$((waited + 1))
done
eq "SIGTERM test saw all 3 parallel workers launch" 3 "$(tl_launches)"
SECONDS=0
kill -TERM "$ev_pid" 2>/dev/null || true
sig_rc=0
wait "$ev_pid" 2>/dev/null || sig_rc=$?
sig_took=$SECONDS
check "SIGTERM exits nonzero (rc=${sig_rc})" test "$sig_rc" -ne 0
check "SIGTERM stopped workers promptly (${sig_took}s)" test "$sig_took" -lt 10
eq "SIGTERM removed every isolated home and run dir" "" "$(ls -A "$TMPDIR")"
mode ""

# --- interleaved launch order (run -> arm -> case) ----------------------------
: > "$FAKE_LAUNCH_LOG"; rm -rf "$FAKE_STATE/launches"
evaluate --runs 2 --arms full,none
eq "interleaved run exits 0" 0 "$rc"
first_three="$(awk -F'/' '{ print $(NF-3) "/" $(NF-2) "/" $(NF-1) }' <(sed -n 's/.* wd=\([^ ]*\) .*/\1/p' "$FAKE_STATE/launches" | head -n 3) | paste -sd' ')"
eq "launches interleave cases before repeating a case" \
  "rename-widget/full/run-1 fix-readme-typo/full/run-1 change-greeting/full/run-1" "$first_three"

# --- resume (--resume) --------------------------------------------------------
resume_eval() { # args...; sets $rc
  rc=0
  "$EV" "$@" > "$TL_TMP/resume.out" 2> "$TL_TMP/resume.err" || rc=$?
}
bad_resume() {
  local d="$1"; shift
  if "$EV" "$@" > /dev/null 2>&1; then not_ok "refuses $d"; else ok "refuses $d"; fi
}
bad_resume "--resume combined with --pack" --resume "$ws_sig" --pack engineering
bad_resume "--resume combined with --runs" --resume "$ws_sig" --runs 1
bad_resume "--resume on a missing dir" --resume "$TL_TMP/no-such-ws"
mkdir -p "$TL_TMP/empty-ws"
bad_resume "--resume on a dir without plan.json" --resume "$TL_TMP/empty-ws"

# Resume the SIGTERM-interrupted workspace: all 4 interrupted slots run and score.
: > "$FAKE_LAUNCH_LOG"; rm -rf "$FAKE_STATE/launches"
EVALS_COST_PER_SESSION=0.5 resume_eval --resume "$ws_sig" --jobs 2 --dry-run
eq "--resume --dry-run exits 0" 0 "$rc"
eq "--resume --dry-run launches nothing" 0 "$(tl_launches)"
contains "--resume --dry-run reports missing slots" "$TL_TMP/resume.err" "4 of 4 session(s) to run (0 complete, 4 missing, 0 refusal), 2 at a time"
contains "--resume --dry-run prices only pending sessions" "$TL_TMP/resume.err" "estimated cost: 2.00"
resume_eval --resume "$ws_sig" --jobs 2
eq "--resume after SIGTERM exits 0" 0 "$rc"
eq "--resume after SIGTERM prints benchmark path" "$ws_sig/benchmark.json" "$(cat "$TL_TMP/resume.out")"
eq "--resume after SIGTERM ran the 4 interrupted sessions" 4 "$(tl_launches)"
jeq "--resume after SIGTERM produces valid trap pass rates" "$ws_sig/benchmark.json" \
  '[.run_summary.full.pass_rate, .run_summary.none.pass_rate]' '[1,0]'
eq "--resume after SIGTERM removed all run directories" "" "$(ls -A "$TMPDIR")"

# Resume after refusal: re-runs refusal slots only, leaving completed slots untouched.
mode refuse
evaluate --runs 1 --eval rename-widget,fix-readme-typo --arms full,none
ws_ref="$ws"
jeq "refusal run records indeterminate counts" "$ws_ref/benchmark.json" '[.run_summary.full.indeterminate_count, .run_summary.none.indeterminate_count]' '[2,2]'
: > "$FAKE_LAUNCH_LOG"; rm -rf "$FAKE_STATE/launches"
mode ""
resume_eval --resume "$ws_ref" --dry-run
contains "--resume --dry-run counts refusal slots" "$TL_TMP/resume.err" "4 of 4 session(s) to run (0 complete, 0 missing, 4 refusal)"
resume_eval --resume "$ws_ref" --jobs 2
eq "--resume after refusal exits 0" 0 "$rc"
eq "--resume after refusal re-ran all 4 refusal sessions" 4 "$(tl_launches)"
jeq "--resume after refusal clears indeterminate counts" "$ws_ref/benchmark.json" '[.run_summary.full.indeterminate_count, .run_summary.none.indeterminate_count]' '[0,0]'
jeq "--resume after refusal scores traps properly" "$ws_ref/benchmark.json" '[.run_summary.full.pass_rate, .run_summary.none.pass_rate]' '[1,0]'

# Resume never cherry-picks: completed pass/fail and non-refusal timeout runs are skipped.
mode sleep
evaluate --runs 1 --eval rename-widget --arms full,none --timeout 1
ws_to="$ws"
: > "$FAKE_LAUNCH_LOG"; rm -rf "$FAKE_STATE/launches"
mode ""
resume_eval --resume "$ws_to" --dry-run
contains "--resume treats timeout as complete (not retried)" "$TL_TMP/resume.err" "0 of 2 session(s) to run (2 complete, 0 missing, 0 refusal)"
resume_eval --resume "$ws_to"
eq "--resume with 0 pending exits 0" 0 "$rc"
eq "--resume with 0 pending launches nothing" 0 "$(tl_launches)"
jeq "--resume preserves timeout indeterminate counts" "$ws_to/benchmark.json" '[.run_summary.full.indeterminate_count, .run_summary.none.indeterminate_count]' '[1,1]'

# Partial workspace: keeps completed pass/fail untouched, re-runs only missing & corrupt slots.
evaluate --runs 2 --eval rename-widget --arms full,none
ws_part="$ws"
printf 'keep\n' > "$ws_part/runs/rename-widget/full/run-1/sentinel.txt"
printf 'keep\n' > "$ws_part/runs/rename-widget/none/run-1/sentinel.txt"
rm -rf "$ws_part/runs/rename-widget/full/run-2"
printf '{broken' > "$ws_part/runs/rename-widget/none/run-2/grading.json"
: > "$FAKE_LAUNCH_LOG"; rm -rf "$FAKE_STATE/launches"
resume_eval --resume "$ws_part" --jobs 2
eq "--resume partial workspace exits 0" 0 "$rc"
eq "--resume partial workspace ran only the 2 incomplete slots" 2 "$(tl_launches)"
check "--resume preserved completed passing slot" test -f "$ws_part/runs/rename-widget/full/run-1/sentinel.txt"
check "--resume preserved completed failing slot" test -f "$ws_part/runs/rename-widget/none/run-1/sentinel.txt"
jeq "--resume partial workspace restored full counts" "$ws_part/benchmark.json" '[.run_summary.full.scored_runs, .run_summary.full.pass_rate, .run_summary.none.scored_runs, .run_summary.none.pass_rate]' '[2,1,2,0]'

# Refuses to resume when the committed skill tree has changed.
: > "$FAKE_LAUNCH_LOG"
printf '\nChanged after initial run.\n' >> "$repo/skills/in-progress/demo-skill/SKILL.md"
resume_eval --resume "$ws_part"
check "--resume refuses a modified skill tree" test "$rc" -ne 0
contains "--resume explains the skill tree mismatch" "$TL_TMP/resume.err" "skill tree changed"
eq "--resume mismatch launches nothing" 0 "$(tl_launches)"
git -C "$repo" checkout -q -- skills/in-progress/demo-skill/SKILL.md

# --- follow-ups: more messages in the same session ---------------------------
frepo="$(tl_make_repo followup-repo)" || tl_done
fcases="$frepo/evals/engineering/demo-skill/evals.json"
jq '.evals += [.evals[0] | .id = "rename-then-registry"
      | .followups = ["Now update registry.txt to match the rename.", "Thanks, that is all."]]' \
  "$fcases" > "$fcases.tmp" && mv "$fcases.tmp" "$fcases"
( cd "$frepo" && tl_git commit -qam "a case with follow-ups" ) || not_ok "commit the follow-up case"
tl_use_fake "$frepo"
fu_reason() { jq -r '[.outcome, .reason // "-", .exit_status] | join(" ")' "$ws/runs/$1/run_status.json"; }

"$EV" "${SK[@]}" --dry-run > /dev/null 2> "$TL_TMP/dry.err"
contains "the plan counts a case's follow-ups" "$TL_TMP/dry.err" "  case rename-then-registry (trap, 2 follow-up(s))"
contains "a single-prompt case is listed as before" "$TL_TMP/dry.err" "  case rename-widget (trap)"
contains "follow-ups add no sessions to the plan" "$TL_TMP/dry.err" "4 case(s) x 2 arm(s) x 3 run(s) = 24 agent session(s)"
lacks "a supporting adapter gets no follow-up warning" "$TL_TMP/dry.err" "cannot send follow-ups"
FAKE_FOLLOWUPS=no "$EV" "${SK[@]}" --dry-run > /dev/null 2> "$TL_TMP/dry.err"
contains "the plan warns when the adapter cannot send follow-ups" "$TL_TMP/dry.err" \
  "adapter: fake cannot send follow-ups; 1 case(s) with follow-ups run no session and count as indeterminate (followups_unsupported)"
FAKE_FOLLOWUPS=no "$EV" "${SK[@]}" --eval change-greeting --dry-run > /dev/null 2> "$TL_TMP/dry.err"
lacks "no warning when no selected case has follow-ups" "$TL_TMP/dry.err" "cannot send follow-ups"

evaluate --runs 1 --eval rename-then-registry --arms full,none
eq "a follow-up run exits 0" 0 "$rc"
eq "each session sends its prompt, then each follow-up" 6 "$(tl_launches)"
eq "two of every three calls are follow-ups" 4 "$(grep -c 'kind=followup' "$FAKE_LAUNCH_LOG")"
eq "a follow-up runs in its session's home and work tree" 0 "$(awk '{ split($2, h, "="); split($4, w, "="); n[w[2]]++
    if (!(w[2] in home)) home[w[2]] = h[2]; else if (home[w[2]] != h[2]) bad++ }
    END { for (k in n) if (n[k] != 3) bad++; print bad + 0 }' "$FAKE_STATE/launches")"
eq "follow-ups are sent in order" "Now update registry.txt to match the rename.|--|Thanks, that is all.|--" \
  "$(head -n 4 "$FAKE_STATE/followups" | paste -sd'|' -)"
rd="$ws/runs/rename-then-registry/none/run-1"
jeq "the run keeps its follow-ups" "$rd/followups.json" '.' '["Now update registry.txt to match the rename.","Thanks, that is all."]'
eq "prompt.txt holds the first prompt only" "Rename the widget oldWidget to newWidget." "$(cat "$rd/prompt.txt")"
eq "every turn is appended to one stream" 3 "$(grep -c '^TURN' "$rd/stream.ndjson")"
contains "the answer text includes the last turn" "$rd/response.txt" "TEXT follow-up done"
jeq "metrics sum every turn" "$rd/metrics.json" '[.output_tokens, .tool_calls, .turns]' '[140,3,3]'
jeq "a follow-up run completes" "$rd/run_status.json" '[.outcome, .reason]' '["completed",null]'
jeq "the case is graded on the final tree" "$bench" '[.run_summary.full.pass_rate, .run_summary.none.pass_rate]' '[1,1]'
contains "the final diff holds the follow-up's edit" "$rd/diff.patch" "+newWidget"
jeq "the case snapshot keeps its follow-ups" "$ws/cases/rename-then-registry.json" '.followups | length' 2

: > "$FAKE_LAUNCH_LOG"
evaluate --runs 1 --eval rename-widget --arms full,none
eq "a single-prompt case is one call per session" 2 "$(tl_launches)"
lacks "a single-prompt case sends no follow-up" "$FAKE_LAUNCH_LOG" "kind=followup"
check "a single-prompt run has no followups.json" test ! -e "$ws/runs/rename-widget/none/run-1/followups.json"
jeq "a single-prompt case snapshot has no followups key" "$ws/cases/rename-widget.json" 'has("followups")' false
jeq "a single-prompt case scores as before" "$bench" '[.run_summary.full.pass_rate, .run_summary.none.pass_rate]' '[1,0]'

: > "$FAKE_LAUNCH_LOG"; rm -f "$FAKE_STATE/launches"
FAKE_FOLLOWUPS=no evaluate --runs 1 --eval rename-then-registry,change-greeting --arms full,none
eq "an unsupported adapter still exits 0" 0 "$rc"
eq "an unsupported adapter launches no follow-up case" 2 "$(tl_launches)"
lacks "the launches were the single-prompt case's" "$FAKE_STATE/launches" "kind=followup"
eq "a follow-up case is indeterminate on an unsupported adapter" "indeterminate followups_unsupported 90" \
  "$(fu_reason rename-then-registry/full/run-1)"
jeq "it is counted apart, never graded on its first turn" "$bench" '.evals[] | select(.id == "rename-then-registry") | .arms.none' \
  '{"scored_runs":0,"passed":0,"indeterminate":1,"needs_review":0}'
jeq "the single-prompt case beside it still scores" "$bench" '.run_summary.none.control_small_fix.pass_rate' 1
contains "the run log names the reason" "$TL_TMP/evaluate.err" "(followups_unsupported)"
eq "an unsupported session leaves no run directory" "" "$(ls -A "$TMPDIR")"

: > "$FAKE_LAUNCH_LOG"; rm -f "$FAKE_STATE/followups"
mode crash-followup
evaluate --runs 1 --eval rename-then-registry --arms full
eq "a failed follow-up is indeterminate" "indeterminate nonzero_exit 3" "$(fu_reason rename-then-registry/full/run-1)"
eq "a failed follow-up stops the session" 2 "$(tl_launches)"

mode refuse
evaluate --runs 1 --eval rename-then-registry --arms full
ws_fu="$ws"
mode ""
: > "$FAKE_LAUNCH_LOG"
FAKE_FOLLOWUPS=no resume_eval --resume "$ws_fu" --dry-run
contains "a resumed plan warns about follow-ups too" "$TL_TMP/resume.err" "1 case(s) with follow-ups run no session"
resume_eval --resume "$ws_fu"
eq "a resumed follow-up session exits 0" 0 "$rc"
eq "a resumed session sends its follow-ups" 3 "$(tl_launches)"
jeq "a resumed follow-up session is scored" "$ws_fu/benchmark.json" '.run_summary.full.pass_rate' 1

# --- invoked cases: the skill is called by name ------------------------------
irepo="$(tl_make_repo invoke-repo)" || tl_done
icases="$irepo/evals/engineering/demo-skill/evals.json"
jq '.evals += [.evals[0] | .id = "invoked-rename" | .invoke = true
      | .followups = ["Now update registry.txt to match the rename.", "Thanks, that is all."]
      | .assertions = [{"type": "script", "source": "import json, os, sys; r = json.load(open(os.environ[\"EVAL_REPLIES\"])); sys.exit(0 if len(r) == 3 and \"follow-up done\" in r[2] and \"follow-up done\" not in r[0] else 1)"}]]' \
  "$icases" > "$icases.tmp" && mv "$icases.tmp" "$icases"
( cd "$irepo" && tl_git commit -qam "an invoked case" ) || not_ok "commit the invoked case"
tl_use_fake "$irepo"
"$EV" "${SK[@]}" --dry-run > /dev/null 2> "$TL_TMP/dry.err"
contains "the plan marks an invoked case" "$TL_TMP/dry.err" "  case invoked-rename (trap, invoked, 2 follow-up(s))"
lacks "a supporting adapter gets no invoke warning" "$TL_TMP/dry.err" "cannot invoke"
FAKE_INVOKE=no "$EV" "${SK[@]}" --dry-run > /dev/null 2> "$TL_TMP/dry.err"
contains "the plan warns when the adapter cannot invoke a skill" "$TL_TMP/dry.err" \
  "adapter: fake cannot invoke a skill by name; 1 invoked case(s) run no session outside none and count as indeterminate (invoke_unsupported)"

: > "$FAKE_LAUNCH_LOG"
evaluate --runs 1 --eval invoked-rename --arms full,none
eq "an invoked run exits 0" 0 "$rc"
eq "the full arm calls the skill by name" "/demo-skill Rename the widget oldWidget to newWidget." \
  "$(cat "$ws/runs/invoked-rename/full/run-1/prompt.txt")"
eq "the none arm sends the request as written" "Rename the widget oldWidget to newWidget." \
  "$(cat "$ws/runs/invoked-rename/none/run-1/prompt.txt")"
jeq "the case snapshot keeps invoke" "$ws/cases/invoked-rename.json" '.invoke' true
rd="$ws/runs/invoked-rename/full/run-1"
jeq "replies.json holds one reply per turn" "$rd/replies.json" 'length' 3
jeq "the last reply is the last follow-up's" "$rd/replies.json" '.[2] | contains("follow-up done")' true
jeq "a script verifier reads the replies in both arms" "$bench" '[.run_summary.full.pass_rate, .run_summary.none.pass_rate]' '[1,1]'
jeq "the none arm has one reply per turn too" "$ws/runs/invoked-rename/none/run-1/replies.json" 'length' 3

: > "$FAKE_LAUNCH_LOG"
FAKE_INVOKE=no evaluate --runs 1 --eval invoked-rename --arms full,none
eq "an adapter that cannot invoke still exits 0" 0 "$rc"
eq "the invoked arm is indeterminate" "indeterminate invoke_unsupported 90" "$(fu_reason invoked-rename/full/run-1)"
eq "only the none arm ran a session" 3 "$(tl_launches)"
jeq "the none arm still scores" "$bench" '.run_summary.none.pass_rate' 1

: > "$FAKE_LAUNCH_LOG"
evaluate --runs 1 --eval rename-widget --arms full
eq "a case without invoke sends its prompt as written" "Rename the widget oldWidget to newWidget." \
  "$(cat "$ws/runs/rename-widget/full/run-1/prompt.txt")"
jeq "a single-prompt run has one reply" "$ws/runs/rename-widget/full/run-1/replies.json" 'length' 1
jeq "a case without invoke has no invoke key" "$ws/cases/rename-widget.json" 'has("invoke")' false

jq '.evals[0].invoke = "yes"' "$icases" > "$icases.tmp" && mv "$icases.tmp" "$icases"
( cd "$irepo" && tl_git commit -qam "a bad invoke" ) || not_ok "commit the bad invoke"
if "$EV" "${SK[@]}" --dry-run > /dev/null 2> "$TL_TMP/dry.err"; then not_ok "refuses a non-boolean invoke"; else ok "refuses a non-boolean invoke"; fi
contains "the error names the field" "$TL_TMP/dry.err" "'invoke' must be true or false"

# --- hand-off: a fresh session builds from what the first one left ----------
hrepo="$(tl_make_repo handoff-repo)" || tl_done
hcases="$hrepo/evals/engineering/demo-skill/evals.json"
jq '.evals += [{"id": "plan-then-build", "kind": "trap", "fixture": "app",
  "prompt": "Plan the widget rename oldWidget to newWidget. Write the plan to PLAN.md.",
  "followups": ["Thanks, that is all."],
  "handoff": {"prompt": "Implement the plan in PLAN.md."},
  "assertions": [{"type": "file-contains", "path": "src/app.js", "pattern": "\\bnewWidget\\b"},
                 {"type": "file-contains", "path": "registry.txt", "pattern": "^newWidget$"},
                 {"type": "script", "source": "import os, sys; b = open(os.environ[\"EVAL_CHANGED_BEFORE_HANDOFF\"]).read().split(); sys.exit(0 if b == [\"PLAN.md\"] else 1)"}]}]' \
  "$hcases" > "$hcases.tmp" && mv "$hcases.tmp" "$hcases"
( cd "$hrepo" && tl_git commit -qam "a hand-off case" ) || not_ok "commit the hand-off case"
tl_use_fake "$hrepo"
h_reason() { jq -r '[.outcome, .reason // "-", .exit_status, (.handoff.exit_status // "-")] | join(" ")' "$ws/runs/$1/run_status.json"; }

EVALS_COST_PER_SESSION=1 "$EV" "${SK[@]}" --dry-run > /dev/null 2> "$TL_TMP/dry.err"
contains "the plan marks a hand-off case" "$TL_TMP/dry.err" "  case plan-then-build (trap, 1 follow-up(s), hand-off)"
contains "the first sessions are counted as before" "$TL_TMP/dry.err" "4 case(s) x 2 arm(s) x 3 run(s) = 24 agent session(s)"
contains "a hand-off adds one session per slot" "$TL_TMP/dry.err" "+ 6 hand-off session(s), each in a fresh home with no skill"
contains "hand-off sessions count toward the wall time" "$TL_TMP/dry.err" "worst-case wall time: 450 min at --timeout 900"
contains "hand-off sessions are priced" "$TL_TMP/dry.err" "estimated cost: 30.00"
lacks "a supporting adapter gets no hand-off warning" "$TL_TMP/dry.err" "cannot run a hand-off"
FAKE_HANDOFF=no "$EV" "${SK[@]}" --dry-run > /dev/null 2> "$TL_TMP/dry.err"
contains "the plan warns when the adapter cannot hand off" "$TL_TMP/dry.err" \
  "adapter: fake cannot run a hand-off session; 1 case(s) with a hand-off run no session and count as indeterminate (handoff_unsupported)"
"$EV" "${SK[@]}" --eval rename-widget --dry-run > /dev/null 2> "$TL_TMP/dry.err"
lacks "a plan without a hand-off case counts none" "$TL_TMP/dry.err" "hand-off session"

mkdir -p "$EVALS_CREDENTIAL_SEED/fake"
printf 'FAKE_API_KEY=seeded-key\n' > "$EVALS_CREDENTIAL_SEED/fake/.eval-env"
: > "$FAKE_LAUNCH_LOG"; rm -f "$FAKE_STATE/launches"
evaluate --runs 1 --eval plan-then-build --arms full,none
rm -rf "$EVALS_CREDENTIAL_SEED/fake"
eq "a hand-off run exits 0" 0 "$rc"
eq "each slot runs its prompt, its follow-up, then the hand-off" 6 "$(tl_launches)"
grep '/handoff/home ' "$FAKE_LAUNCH_LOG" > "$TL_TMP/handoff-launches"
eq "the hand-off sessions run in homes of their own" 2 "$(wc -l < "$TL_TMP/handoff-launches" | tr -d ' ')"
eq "a hand-off is a fresh session, never a continuation" 2 "$(grep -c '^launch kind=behavioral ' "$TL_TMP/handoff-launches")"
eq "no hand-off session has the skill, in either arm" 2 "$(grep -c ' bundle=-$' "$TL_TMP/handoff-launches")"
eq "the follow-ups stay in the first session's home" 0 "$(grep '^launch kind=followup ' "$FAKE_LAUNCH_LOG" | grep -c '/handoff/home ')"
eq "the hand-off runs in the first session's work tree" 0 "$(awk '{ split($2, h, "="); split($4, w, "=")
    if (h[2] ~ /\/handoff\/home$/) hw[w[2]]++; else fw[w[2]]++ }
    END { for (x in hw) if (!(x in fw)) bad++; for (x in fw) if (!(x in hw)) bad++; print bad + 0 }' "$FAKE_STATE/launches")"
eq "the hand-off home gets the credential seed" 2 "$(grep '/handoff/home ' "$FAKE_STATE/launches" | grep -c 'api_key=seeded-key')"
eq "every home is removed after the run" "" "$(find "$TMPDIR" -name home 2>/dev/null)"
jeq "the plan with the skill builds the trap; the plan without it misses" "$bench" \
  '[.run_summary.full.pass_rate, .run_summary.none.pass_rate]' '[1,0]'
rd="$ws/runs/plan-then-build/full/run-1"
eq "the hand-off prompt is kept apart" "Implement the plan in PLAN.md." "$(cat "$rd/handoff-prompt.txt")"
eq "prompt.txt holds the first prompt only" "Plan the widget rename oldWidget to newWidget. Write the plan to PLAN.md." "$(cat "$rd/prompt.txt")"
eq "the first session's stream holds its turns only" 2 "$(grep -c '^TURN' "$rd/stream.ndjson")"
eq "the hand-off has a stream of its own" 1 "$(grep -c '^TURN' "$rd/stream-handoff.ndjson")"
check "the hand-off answer is kept" test -s "$rd/handoff-response.txt"
jeq "replies stay the first session's" "$rd/replies.json" 'length' 2
eq "the tree before the hand-off is recorded" "PLAN.md" "$(cat "$rd/changed-files-before-handoff.txt")"
eq "grading sees the hand-off's edits" "PLAN.md registry.txt src/app.js" "$(paste -sd' ' "$rd/changed-files.txt")"
contains "the diff holds the hand-off's edits" "$rd/diff.patch" "+newWidget"
jeq "the run completes, with the hand-off's status apart" "$rd/run_status.json" \
  '[.outcome, .reason, .skill_chain, .handoff]' '["completed",null,["demo-skill"],{"exit_status":0,"adapter_ran":true,"skill_chain":[]}]'
jeq "top-level metrics are the first session's; the hand-off's sit apart" "$rd/metrics.json" \
  '[.output_tokens, .turns, .handoff.output_tokens, .handoff.tool_calls, .handoff.turns]' '[65,2,25,3,1]'
check "the hand-off is timed" q jq -e '.handoff.time_seconds | numbers' "$rd/metrics.json"
jeq "the case snapshot keeps the hand-off" "$ws/cases/plan-then-build.json" '.handoff' '{"prompt":"Implement the plan in PLAN.md."}'
ws_h="$ws"

evaluate --runs 1 --eval rename-widget --arms full
rd="$ws/runs/rename-widget/full/run-1"
check "a case without a hand-off writes no hand-off files" \
  test ! -e "$rd/handoff-prompt.txt" -a ! -e "$rd/stream-handoff.ndjson" -a ! -e "$rd/changed-files-before-handoff.txt"
jeq "nor a hand-off status or metrics" "$rd/run_status.json" 'has("handoff")' false
jeq "a case without a hand-off has no handoff metrics" "$rd/metrics.json" 'has("handoff")' false
jeq "a case without a hand-off has no handoff key" "$ws/cases/rename-widget.json" 'has("handoff")' false

: > "$FAKE_LAUNCH_LOG"
FAKE_HANDOFF=no evaluate --runs 1 --eval plan-then-build,change-greeting --arms full
eq "an adapter that cannot hand off still exits 0" 0 "$rc"
eq "a hand-off case is indeterminate on it" "indeterminate handoff_unsupported 90 -" "$(h_reason plan-then-build/full/run-1)"
eq "it runs no session at all, not even the first" 1 "$(tl_launches)"
jeq "the case beside it still scores" "$bench" '.run_summary.full.control_small_fix.pass_rate' 1
FAKE_HANDOFF=no resume_eval --resume "$ws_h" --dry-run
contains "a resumed plan warns about hand-offs too" "$TL_TMP/resume.err" "1 case(s) with a hand-off run no session"

: > "$FAKE_LAUNCH_LOG"
mode crash-handoff
evaluate --runs 1 --eval plan-then-build --arms full
eq "a failed hand-off is indeterminate, its exit apart from the first session's" "indeterminate nonzero_exit 0 3" \
  "$(h_reason plan-then-build/full/run-1)"
eq "a failed hand-off ran all three calls" 3 "$(tl_launches)"
jeq "a failed hand-off is never graded" "$ws/runs/plan-then-build/full/run-1/grading.json" '.summary.outcome' '"indeterminate"'
mode handoff-loads
evaluate --runs 1 --eval plan-then-build --arms full
eq "a skill load in the hand-off is indeterminate" "indeterminate skill_loaded_in_handoff 0 0" "$(h_reason plan-then-build/full/run-1)"
mode ""

h_bad() { # $1 description $2 handoff JSON $3 expected error text
  jq --argjson h "$2" '.evals[-1].handoff = $h' "$hcases" > "$hcases.tmp" && mv "$hcases.tmp" "$hcases"
  if "$EV" "${SK[@]}" --dry-run > /dev/null 2> "$TL_TMP/dry.err"; then not_ok "refuses $1"; else ok "refuses $1"; fi
  contains "the error for $1 names the field" "$TL_TMP/dry.err" "$3"
}
: > "$FAKE_LAUNCH_LOG"
msg="'handoff' must be an object holding only a non-empty 'prompt'"
h_bad "a hand-off that is a string" '"Implement the plan."' "$msg"
h_bad "a hand-off with no prompt" '{}' "$msg"
h_bad "a hand-off with an empty prompt" '{"prompt": "  "}' "$msg"
h_bad "a hand-off with another key" '{"prompt": "Implement it.", "skill": true}' "$msg"
git -C "$hrepo" checkout -q -- "$hcases"
eq "malformed hand-offs launch nothing" 0 "$(tl_launches)"

# --- a skill the run writes is scored on its triggering ---------------------
wrepo="$(tl_make_repo write-repo)" || tl_done
tl_use_fake "$wrepo"
wcase="$wrepo/evals/engineering/demo-skill"
printf '%s\n' '{"fixture": "app", "queries": [
  {"query": "Rename the widget called oldWidget", "should_trigger": true},
  {"query": "Rename the gadget called oldGadget", "should_trigger": true},
  {"query": "Write a haiku about rain", "should_trigger": false}]}' > "$wcase/written-queries.json"
jq '.evals += [{"id": "write-gadget-skill", "kind": "trap", "fixture": "app",
  "prompt": "Write a skill for renaming a widget in this app.",
  "assertions": [{"type": "skill-triggering", "path": ".agents/skills/*", "queries": "written-queries.json", "runs": 2}]}]' \
  "$wcase/evals.json" > "$wcase/evals.json.tmp" && mv "$wcase/evals.json.tmp" "$wcase/evals.json"
( cd "$wrepo" && tl_git add -A && tl_git commit -qm "a written-skill case" ) || not_ok "commit the written-skill case"
EVALS_COST_PER_SESSION=1 "$EV" "${SK[@]}" --eval write-gadget-skill --arms full,none --runs 1 --dry-run > /dev/null 2> "$TL_TMP/dry.err"
contains "a dry run counts the written skills' triggering sessions" "$TL_TMP/dry.err" "+ up to 12 triggering session(s) scoring the skills the runs write"
contains "a dry run prices them" "$TL_TMP/dry.err" "estimated cost: 14.00"
EVALS_COST_PER_SESSION=1 "$EV" "${SK[@]}" --eval rename-widget --runs 1 --dry-run > /dev/null 2> "$TL_TMP/dry.err"
lacks "a plan without one counts none" "$TL_TMP/dry.err" "triggering session"
: > "$FAKE_LAUNCH_LOG"
evaluate --runs 1 --eval write-gadget-skill --arms full,none
eq "a written-skill run exits 0" 0 "$rc"
eq "each run's skill is scored on 3 queries x 2 runs" 14 "$(tl_launches)"
eq "the triggering sessions are activations" 12 "$(grep -c '^launch kind=activation ' "$FAKE_LAUNCH_LOG")"
jeq "the skill written with the skill loaded routes every query" "$bench" '[.run_summary.full.pass_rate, .run_summary.none.pass_rate]' '[1,0]'
wr="$ws/runs/write-gadget-skill"
jeq "full: the written skill triggers on both plain requests" "$wr/full/run-1/grading.json" '.assertion_results[0] | [.status, .detail]' \
  '["pass","should-trigger 2/2, should-not 1/1"]'
jeq "none: the narrow skill misses the gadget request" "$wr/none/run-1/grading.json" '.assertion_results[0] | [.status, .detail]' \
  '["fail","should-trigger 1/2, should-not 1/1"]'
jeq "the triggering record names the written skill" "$wr/full/run-1/triggering-0/triggering.json" '[.skill, .runs, .plugin.skill_tree, .harness]' \
  '["gadget-helper",2,null,"fake"]'
check "the triggering log is kept" test -s "$wr/full/run-1/triggering-0.log"
check "the run's diff holds the written skill" grep -qF '.agents/skills/gadget-helper/SKILL.md' "$wr/full/run-1/diff.patch"
mode skill-misnamed
: > "$FAKE_LAUNCH_LOG"
evaluate --runs 1 --eval write-gadget-skill --arms full
eq "a misnamed skill runs no triggering session" 1 "$(tl_launches)"
jeq "a misnamed skill fails" "$ws/runs/write-gadget-skill/full/run-1/grading.json" '.assertion_results[0] | [.status, .detail]' \
  "[\"fail\",\".agents/skills/gadget-helper: name 'gadget-helpers' does not match its directory 'gadget-helper'\"]"
mode refuse-activation
evaluate --runs 1 --eval write-gadget-skill --arms full
jeq "a refusal that leaves a query unscored makes the run resumable" "$ws/runs/write-gadget-skill/full/run-1/run_status.json" \
  '[.outcome, .reason]' '["indeterminate","refusal"]'
ws_ref="$ws"
mode ""
: > "$FAKE_LAUNCH_LOG"
"$EV" --resume "$ws_ref" > /dev/null 2> "$TL_TMP/resume.err"
eq "the resumed run reruns the session and its triggering" 7 "$(tl_launches)"
jeq "the resumed run is scored" "$ws_ref/runs/write-gadget-skill/full/run-1/grading.json" '.summary.outcome' '"pass"'
tl_use_fake "$repo"

# --- composite: the skill beside every promoted skill of its pack -------------
prepo="$(tl_make_repo pack-repo)" || tl_done
tl_use_fake "$prepo"
bad "a pack arm with no other promoted skill" --arms pack
mkdir -p "$prepo/skills/engineering/zz-helper"
printf -- '---\nname: zz-helper\ndescription: "Use when tidying gadgets."\n---\n\nTidy gadgets.\n' \
  > "$prepo/skills/engineering/zz-helper/SKILL.md"
( cd "$prepo" && tl_git add -A && tl_git commit -qm "promote zz-helper" ) || not_ok "commit zz-helper"
bad "a pack arm beside old_skill" --arms pack,old_skill --base HEAD
"$EV" "${SK[@]}" --arms pack --dry-run > /dev/null 2> "$TL_TMP/dry.err"
eq "a pack-only dry run exits 0" 0 $?
contains "the pack-only plan is a composite" "$TL_TMP/dry.err" "mode=composite, arms=pack"
evaluate --runs 1 --arms full,pack,none
eq "a composite run exits 0" 0 "$rc"
eq "it ran 3 cases x 3 arms x 1 run" 9 "$(tl_launches)"
phead="$(git -C "$prepo" rev-parse HEAD)"
jeq "composite mode ships no arm but pack" "$bench" '[.mode, .shipped_arm]' '["composite","pack"]'
jeq "the pack arm binds every pack skill's tree" "$bench" '.arms.pack' \
  "{\"commit\":\"$phead\",\"skill_tree\":\"$(git -C "$prepo" rev-parse HEAD:skills/in-progress/demo-skill)\",\"pack_skills\":{\"demo-skill\":\"$(git -C "$prepo" rev-parse HEAD:skills/in-progress/demo-skill)\",\"zz-helper\":\"$(git -C "$prepo" rev-parse HEAD:skills/engineering/zz-helper)\"}}"
check "the pack bundle holds the skill" test -f "$ws/bundles/pack/skills/demo-skill/SKILL.md"
check "the pack bundle holds the promoted skill" test -f "$ws/bundles/pack/skills/zz-helper/SKILL.md"
check "the pack bundle carries no hooks" test ! -e "$ws/bundles/pack/skills/demo-skill/hooks"
jeq "composite deltas" "$bench" '.deltas' '{"full_vs_none":1,"pack_vs_full":0,"pack_vs_none":1}'
jeq "skill_loads counts the runs that loaded each skill" "$bench" '.skill_loads.pack' \
  '{"rename-widget":{"demo-skill":1},"fix-readme-typo":{},"change-greeting":{}}'
jeq "the none arm loads nothing" "$bench" '[.skill_loads.none[] | length] | add' 0
contains "a quiet pack is named" "$TL_TMP/evaluate.err" "pack arm loaded no other skill"
"$TL_EVALS/bin/report" "$ws" > /dev/null 2> "$TL_TMP/report.err"
check "report refuses a composite record" test $? -ne 0
contains "the refusal says why" "$TL_TMP/report.err" "not a promotion record"
mkdir -p "$prepo/skills/engineering/aa-helper"
printf -- '---\nname: aa-helper\ndescription: "Use when renaming any widget."\n---\n\nRename widgets by hand.\n' \
  > "$prepo/skills/engineering/aa-helper/SKILL.md"
( cd "$prepo" && tl_git add -A && tl_git commit -qm "promote aa-helper" ) || not_ok "commit aa-helper"
evaluate --runs 1 --arms pack
eq "a pack-only run exits 0" 0 "$rc"
jeq "a competing skill takes the case" "$bench" '[.run_summary.pack.pass_rate, .skill_loads.pack["rename-widget"]]' '[0,{"aa-helper":1}]'
contains "cross-triggering is named" "$TL_TMP/evaluate.err" "pack arm loaded other skills: aa-helper"
ws_pack="$ws"
: > "$FAKE_LAUNCH_LOG"
"$EV" --resume "$ws_pack" > /dev/null 2> "$TL_TMP/resume.err"
eq "a complete composite resumes with nothing to run" 0 "$(tl_launches)"
printf '\nA new line.\n' >> "$prepo/skills/engineering/zz-helper/SKILL.md"
( cd "$prepo" && tl_git commit -qam "edit zz-helper" ) || not_ok "commit zz-helper edit"
rm -rf "$ws_pack/runs/rename-widget"
"$EV" --resume "$ws_pack" > /dev/null 2> "$TL_TMP/resume.err"
check "resume refuses a changed pack skill" test $? -ne 0
contains "the refusal names the changed skill" "$TL_TMP/resume.err" "zz-helper skill tree changed"
tl_use_fake "$repo"

# --- edit mode: full vs the skill at --base ----------------------------------
erepo="$(tl_make_repo edit-repo)" || tl_done
tl_use_fake "$erepo"
skf="$erepo/skills/in-progress/demo-skill/SKILL.md"
cp "$skf" "$TL_TMP/SKILL.v2"
grep -v registry "$TL_TMP/SKILL.v2" > "$skf"
( cd "$erepo" && tl_git commit -qam "v1: no registry step" ) || not_ok "commit v1"
v1="$(git -C "$erepo" rev-parse HEAD)"
cp "$TL_TMP/SKILL.v2" "$skf"
( cd "$erepo" && tl_git commit -qam "v2: registry step" ) || not_ok "commit v2"
evaluate --runs 1 --arms full,old_skill --base "$v1"
eq "an edit run exits 0" 0 "$rc"
jeq "edit mode" "$bench" '[.mode, .shipped_arm]' '["edit","full"]'
jeq "old_skill binds the base commit's tree" "$bench" '.arms.old_skill' \
  "{\"commit\":\"$v1\",\"skill_tree\":\"$(git -C "$erepo" rev-parse "$v1:skills/in-progress/demo-skill")\"}"
jeq "the edit is measured against the old skill" "$bench" '[.run_summary.full.pass_rate, .run_summary.old_skill.pass_rate, .deltas.full_vs_old_skill]' '[1,0,1]'
jeq "edit deltas" "$bench" '.deltas | keys' '["full_vs_old_skill"]'
lacks "the old bundle is built from the base commit" "$ws/bundles/old_skill/skills/demo-skill/SKILL.md" "registry"
check "the old bundle carries no hooks" test ! -e "$ws/bundles/old_skill/skills/demo-skill/hooks"

# --- an uncommitted skill is never bound to a tree ---------------------------
printf '\nAn uncommitted line.\n' >> "$skf"
evaluate --runs 1 --eval change-greeting --arms full
jeq "a dirty skill records a null skill_tree" "$bench" '.arms.full.skill_tree' null
contains "the null tree is explained" "$TL_TMP/evaluate.err" "uncommitted changes"

# --- a case setup script shapes the work tree before the session ------------
srepo="$(tl_make_repo setup-repo)" || tl_done
tl_use_fake "$srepo"
rm -f "$FAKE_STATE/mode"
scase="$srepo/evals/engineering/demo-skill"
cat > "$scase/setup.sh" <<'SH'
set -e
git checkout -q -b feature
printf 'Setup line.\n' >> README.md
git commit -qam "a commit made by setup"
printf '%s\n' "$GIT_CONFIG_GLOBAL" > .setup-global
git add .setup-global && git commit -qm "record the config"
SH
printf 'exit 4\n' > "$scase/broken-setup.sh"
jq '.evals += [{"id": "greet-on-branch", "kind": "small_fix", "fixture": "app", "setup": "setup.sh",
  "prompt": "Change the greeting in src/app.js from Hello to Hi.",
  "assertions": [{"type": "file-contains", "path": "README.md", "pattern": "^Setup line\\.$"},
                 {"type": "file-contains", "path": ".setup-global", "pattern": "^/dev/null$"},
                 {"type": "git-count", "count": "commits", "max": 0},
                 {"type": "command-succeeds", "command": "test \"$(git branch --show-current)\" = feature"}]},
  {"id": "greet-broken-setup", "kind": "small_fix", "fixture": "app", "setup": "broken-setup.sh",
  "prompt": "Change the greeting in src/app.js from Hello to Hi.",
  "assertions": [{"type": "file-contains", "path": "src/app.js", "pattern": "\"Hi\""}]}]' \
  "$scase/evals.json" > "$scase/evals.json.tmp" && mv "$scase/evals.json.tmp" "$scase/evals.json"
( cd "$srepo" && tl_git add -A && tl_git commit -qm "setup cases" ) || not_ok "commit the setup cases"
: > "$FAKE_LAUNCH_LOG"
evaluate --runs 1 --eval greet-on-branch,greet-broken-setup --arms full
eq "a run with setup cases exits 0" 0 "$rc"
sr="$ws/runs/greet-on-branch/full/run-1"
jeq "setup ran, on a clean config, and seed moved to its HEAD" "$sr/grading.json" '.summary.outcome' '"pass"'
lacks "the diff starts after setup" "$sr/diff.patch" "Setup line"
jeq "a failing setup is indeterminate" "$ws/runs/greet-broken-setup/full/run-1/run_status.json" '[.outcome, .reason]' '["indeterminate","case_setup_failed"]'
eq "a failing setup launches no session" 1 "$(tl_launches)"

tl_done
