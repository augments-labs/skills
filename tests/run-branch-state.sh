#!/usr/bin/env bash
# Offline tests for skills/engineering/finishing-a-branch/scripts/branch-state.sh.
# Builds throwaway repositories with a bare "remote". No network, no model call.

set -uo pipefail
export LC_ALL=C
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
script="$repo/skills/engineering/finishing-a-branch/scripts/branch-state.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com

pass=0 failed=0
ok() { pass=$((pass + 1)); echo "  ok    $*"; }
bad() { failed=$((failed + 1)); echo "  FAIL  $*"; }

# field JSON-path expected: compare one value with python3 (stdlib only).
check() { # description, json file, python expression on d, expected
  local got
  got=$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(json.dumps(eval(sys.argv[2])))' "$2" "$3" 2>&1)
  if [ "$got" = "$4" ]; then ok "$1"; else bad "$1 (got $got, want $4)"; fi
}

g() { git -C "$work" "$@" -q >/dev/null 2>&1 || git -C "$work" "$@" >/dev/null 2>&1; }

# Fixture: origin (bare) with main; clone "work" on feature with one pushed and
# one unpushed commit, a teammate commit on the remote branch, a dirty tree,
# an ignored file, a spike branch never pushed, and a second worktree.
remote="$tmp/origin.git" work="$tmp/work" other="$tmp/other"
git init -q --bare -b main "$remote"
git clone -q "$remote" "$work" 2>/dev/null
printf 'a\n' > "$work/a.txt"; printf '.env\n' > "$work/.gitignore"
g add -A; g commit -m base; g push origin main
g switch -c feature; printf 'b\n' > "$work/b.txt"; g add -A; g commit -m pushed
g push -u origin feature
git clone -q -b feature "$remote" "$other" 2>/dev/null
printf 'c\n' > "$other/c.txt"; git -C "$other" add -A; git -C "$other" commit -qm teammate; git -C "$other" push -q origin feature 2>/dev/null
g fetch
printf 'd\n' > "$work/d.txt"; g add -A; g commit -m unpushed
printf 'x\n' >> "$work/a.txt"; printf 'new\n' > "$work/u.txt"; printf 'S=1\n' > "$work/.env"
g branch spike main; git -C "$work" switch -q spike; printf 's\n' > "$work/s.txt"
git -C "$work" add s.txt; git -C "$work" commit -qm spike; git -C "$work" switch -q feature
g worktree add "$tmp/wt" spike 2>/dev/null || git -C "$work" worktree add -q -b wtb "$tmp/wt" main
printf 'secret\n' > "$tmp/wt/.env"

out="$tmp/state.json"
(cd "$work" && bash "$script") > "$out" 2>"$tmp/err"; rc=$?
[ $rc = 0 ] && ok "exits 0 in a repository" || { bad "exit $rc"; cat "$tmp/err"; }
check "branch name" "$out" 'd["branch"]' '"feature"'
check "upstream" "$out" 'd["upstream"]["name"]' '"origin/feature"'
check "ahead by the unpushed commit" "$out" 'd["upstream"]["ahead"]' '1'
check "behind by the teammate commit" "$out" 'd["upstream"]["behind"]' '1'
check "teammate commit listed" "$out" 'd["upstream"]["behind_commits"][0].split(" ",1)[1]' '"teammate"'
check "published" "$out" 'd["published"]' 'true'
check "unpushed count" "$out" 'd["unpushed"]["count"]' '1'
check "base detected" "$out" 'd["base"]["ref"]' '"origin/main"'
check "commits ahead of base" "$out" 'd["base"]["commit_count"]' '2'
check "dirty counts" "$out" '[d["dirty"][k] for k in ("staged","unstaged","untracked","ignored")]' '[0, 1, 1, 1]'
check "ignored path listed" "$out" 'd["dirty_paths"]["ignored"]' '[".env"]'
check "worktree ignored file counted" "$out" '[w["dirty"]["ignored"] for w in d["worktrees"] if not w["current"]]' '[1]'
check "spike is the only copy" "$out" '[b["only_copy"] for b in d["branches"] if b["name"]=="spike"]' '[1]'
check "main has nothing unique" "$out" '[b["only_copy"] for b in d["branches"] if b["name"]=="main"]' '[0]'

# Upstream gone: delete the remote branch and prune.
git -C "$other" push -q origin --delete feature 2>/dev/null; g fetch --prune
(cd "$work" && bash "$script") > "$out" 2>/dev/null
check "upstream gone" "$out" 'd["upstream"]["gone"]' 'true'
check "branch marked gone" "$out" '[b["upstream_gone"] for b in d["branches"] if b["name"]=="feature"]' '[true]'

# --limit caps lists, not counts.
(cd "$work" && bash "$script" --limit 1) > "$out" 2>/dev/null
check "--limit caps lists" "$out" 'len(d["base"]["commits"])' '1'
check "--limit keeps counts" "$out" 'd["base"]["commit_count"]' '2'

# Detached HEAD.
git -C "$work" switch -q --detach HEAD
(cd "$work" && bash "$script") > "$out" 2>/dev/null
check "detached" "$out" '[d["detached"], d["branch"]]' '[true, null]'

# Errors: exit 2 with a message on stderr, nothing on stdout.
for args in "--limit x" "--bogus" "--base no-such-ref"; do
  # shellcheck disable=SC2086
  (cd "$work" && bash "$script" $args) >"$tmp/o" 2>"$tmp/e"; rc=$?
  if [ $rc = 2 ] && [ ! -s "$tmp/o" ] && grep -q '^Error:' "$tmp/e"; then ok "rejects $args"; else bad "$args (exit $rc)"; fi
done
(cd "$tmp" && bash "$script") >"$tmp/o" 2>"$tmp/e"; rc=$?
[ $rc = 2 ] && grep -q 'not inside a git work tree' "$tmp/e" && ok "outside a repository exits 2" || bad "outside a repository (exit $rc)"
bash "$script" --help | grep -q '^Exit codes' && ok "--help lists exit codes" || bad "--help"

echo "branch-state: $pass passed, $failed failed"
[ "$failed" = 0 ]
