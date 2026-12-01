#!/usr/bin/env bash
# Prints the local git state a branch is finished from, as JSON.
# Read-only: it never fetches, commits, pushes, or changes refs or files.
set -uo pipefail
export LC_ALL=C

usage() {
  cat <<'USAGE'
Usage: bash scripts/branch-state.sh [--base REF] [--limit N]

Prints, as JSON on stdout, the state of the current branch, its remote, its
working tree, every worktree, and every local branch. Read-only. Remote facts
come from remote-tracking refs, so they are only as fresh as your last
`git fetch`; fetch first when the remote matters.

Options:
  --base REF   Compare against REF (default: origin/HEAD, else origin/main,
               origin/master, main, master).
  --limit N    Cap each listed commit or path at N entries (default 20).
               Counts are always exact.
  --help       Show this message.

Key fields:
  upstream.gone        the branch tracked a remote branch that no longer exists
  upstream.behind      commits on the remote branch that HEAD lacks
  unpushed             commits on HEAD that no remote-tracking ref has
  published            some of this branch's commits are on a remote, or it
                       has an upstream: rewriting it changes shared history
  dirty                staged, unstaged, untracked, and ignored paths
  worktrees[].dirty    the same counts for each worktree (ignored files are
                       deleted by `git worktree remove` without warning)
  branches[].only_copy commits on that branch that no remote and no other
                       local branch has; deleting the branch loses them

Exit codes: 0 state printed, 2 bad arguments or not inside a git work tree.
USAGE
}

base_arg="" limit=20
while [ $# -gt 0 ]; do
  case "$1" in
    --base) base_arg="${2:-}"; [ -n "$base_arg" ] || { echo "Error: --base needs a ref, e.g. --base origin/main." >&2; exit 2; }; shift 2 ;;
    --limit) limit="${2:-}"; case "$limit" in ''|*[!0-9]*) echo "Error: --limit must be a whole number. Received: \"${2:-}\"." >&2; exit 2 ;; esac; shift 2 ;;
    --help|-h) usage; exit 0 ;;
    *) echo "Error: unknown option \"$1\". Run with --help for the options." >&2; exit 2 ;;
  esac
done

git rev-parse --is-inside-work-tree >/dev/null 2>&1 || {
  echo "Error: not inside a git work tree. Run this from the repository whose branch you are finishing." >&2
  exit 2
}

jstr() { # one JSON string
  local s=$1
  s=${s//\\/\\\\}; s=${s//\"/\\\"}; s=${s//$'\t'/\\t}; s=${s//$'\r'/\\r}; s=${s//$'\n'/\\n}
  printf '"%s"' "$s"
}
jopt() { if [ -n "${1:-}" ]; then jstr "$1"; else printf 'null'; fi; }
jbool() { if [ "${1:-0}" = 1 ]; then printf 'true'; else printf 'false'; fi; }
jlines() { # stdin lines -> JSON array, capped at $limit
  local first=1 n=0 line
  printf '['
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    n=$((n + 1)); [ "$limit" -gt 0 ] && [ "$n" -gt "$limit" ] && continue
    [ $first = 1 ] || printf ','
    first=0; jstr "$line"
  done
  printf ']'
}
count() { grep -c . || true; }
ref_ok() { git rev-parse --verify --quiet "$1^{commit}" >/dev/null 2>&1; }

root=$(git rev-parse --show-toplevel)
head=$(git rev-parse --verify --quiet HEAD 2>/dev/null || true)
branch=$(git symbolic-ref --quiet --short HEAD 2>/dev/null || true)

# Upstream.
upstream="" up_gone=0 ahead=null behind=null behind_list=""
if [ -n "$branch" ]; then
  up_cfg=$(git config --get "branch.$branch.merge" 2>/dev/null || true)
  upstream=$(git rev-parse --abbrev-ref --symbolic-full-name "@{u}" 2>/dev/null || true)
  # Some git versions still name @{u} after the remote branch is deleted.
  if [ -n "$up_cfg" ] && { [ -z "$upstream" ] || ! git rev-parse --verify --quiet "refs/remotes/$upstream" >/dev/null 2>&1; }; then
    up_gone=1
    upstream="$(git config --get "branch.$branch.remote" 2>/dev/null || echo origin)/${up_cfg#refs/heads/}"
  fi
  if [ -n "$upstream" ] && [ $up_gone = 0 ] && [ -n "$head" ]; then
    read -r ahead behind < <(git rev-list --left-right --count "HEAD...$upstream" 2>/dev/null | tr '\t' ' ')
    behind_list=$(git log --format='%h %s' "HEAD..$upstream" 2>/dev/null)
  fi
fi

# Base.
base=""
if [ -n "$base_arg" ]; then
  ref_ok "$base_arg" || { echo "Error: --base \"$base_arg\" is not a commit here. Try a branch such as origin/main." >&2; exit 2; }
  base=$base_arg
else
  oh=$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null || true)
  for c in $oh origin/main origin/master main master; do
    [ "$c" = "$branch" ] || [ "$c" = "$upstream" ] && continue
    ref_ok "$c" && { base=$c; break; }
  done
fi

commits="" commit_count=null merged=null
if [ -n "$base" ] && [ -n "$head" ]; then
  commits=$(git log --format='%h %s' "$base..HEAD")
  commit_count=$(printf '%s\n' "$commits" | count)
  if git merge-base --is-ancestor HEAD "$base" 2>/dev/null; then merged=true; else merged=false; fi
fi

unpushed="" unpushed_count=0 published=0
if [ -n "$head" ]; then
  unpushed=$(git log --format='%h %s' HEAD --not --remotes)
  unpushed_count=$(printf '%s\n' "$unpushed" | count)
  if [ -n "$upstream" ] && [ $up_gone = 0 ]; then published=1
  elif [ -n "$base" ] && [ "$commit_count" != 0 ] && [ "$unpushed_count" -lt "$commit_count" ]; then published=1
  fi
fi

# Working tree of a given worktree path: prints "staged unstaged untracked ignored conflicts".
tree_counts() {
  git -C "$1" status --porcelain=v1 --ignored 2>/dev/null | awk '
    /^\?\? / { u++; next } /^!! / { i++; next }
    { x = substr($0, 1, 1); y = substr($0, 2, 1)
      if (x == "U" || y == "U" || (x == "A" && y == "A") || (x == "D" && y == "D")) { c++; next }
      if (x != " ") s++; if (y != " ") m++ }
    END { printf "%d %d %d %d %d\n", s, m, u, i, c }'
}
tree_json() { # $1 path
  local s m u i c
  read -r s m u i c < <(tree_counts "$1")
  printf '{"staged":%s,"unstaged":%s,"untracked":%s,"ignored":%s,"conflicts":%s,"clean":%s}' \
    "$s" "$m" "$u" "$i" "$c" "$(jbool "$([ $((s + m + u + i + c)) = 0 ] && echo 1)")"
}

status=$(git status --porcelain=v1 --ignored 2>/dev/null)
paths_of() { printf '%s\n' "$status" | grep -E "$1" | cut -c4-; }

gitdir=$(git rev-parse --git-dir)
op=""
for f in rebase-merge:rebase rebase-apply:rebase MERGE_HEAD:merge CHERRY_PICK_HEAD:cherry-pick REVERT_HEAD:revert BISECT_LOG:bisect; do
  [ -e "$gitdir/${f%%:*}" ] && { op=${f#*:}; break; }
done

# Branches: commits only that branch holds.
branch_json() {
  local first=1 b others up gone only merged_b
  printf '['
  while IFS= read -r b; do
    [ -n "$b" ] || continue
    others=$(git for-each-ref --format='%(refname)' refs/heads | grep -vxF "refs/heads/$b")
    # shellcheck disable=SC2086
    only=$(git rev-list --count "refs/heads/$b" --not --remotes $others 2>/dev/null || echo null)
    up=$(git for-each-ref --format='%(upstream:short)' "refs/heads/$b")
    gone=0; git for-each-ref --format='%(upstream:track)' "refs/heads/$b" | grep -q gone && gone=1
    if [ -n "$base" ] && git merge-base --is-ancestor "refs/heads/$b" "$base" 2>/dev/null; then merged_b=true; else merged_b=false; fi
    [ $first = 1 ] || printf ','
    first=0
    printf '{"name":%s,"current":%s,"upstream":%s,"upstream_gone":%s,"merged_into_base":%s,"only_copy":%s}' \
      "$(jstr "$b")" "$(jbool "$([ "$b" = "$branch" ] && echo 1)")" "$(jopt "$up")" "$(jbool $gone)" \
      "$([ -n "$base" ] && echo "$merged_b" || echo null)" "$only"
  done < <(git for-each-ref --format='%(refname:short)' refs/heads)
  printf ']'
}

worktree_json() {
  local first=1 path="" wb="" whead="" locked=0 line
  printf '['
  emit() {
    [ -n "$path" ] || return 0
    [ $first = 1 ] || printf ','
    first=0
    printf '{"path":%s,"branch":%s,"head":%s,"current":%s,"locked":%s,"dirty":' \
      "$(jstr "$path")" "$(jopt "$wb")" "$(jopt "$whead")" "$(jbool "$([ "$path" = "$root" ] && echo 1)")" "$(jbool $locked)"
    if [ -d "$path" ]; then tree_json "$path"; else printf 'null'; fi
    printf '}'
  }
  while IFS= read -r line; do
    case "$line" in
      "worktree "*) emit; path=${line#worktree }; wb=""; whead=""; locked=0 ;;
      "HEAD "*) whead=${line#HEAD }; whead=${whead:0:12} ;;
      "branch "*) wb=${line#branch refs/heads/} ;;
      locked*) locked=1 ;;
    esac
  done < <(git worktree list --porcelain)
  emit
  printf ']'
}

{
  printf '{"root":%s,"branch":%s,"head":%s,"detached":%s,"in_progress":%s,' \
    "$(jstr "$root")" "$(jopt "$branch")" "$(jopt "${head:0:12}")" "$(jbool "$([ -z "$branch" ] && echo 1)")" "$(jopt "$op")"
  printf '"upstream":{"name":%s,"gone":%s,"ahead":%s,"behind":%s,"behind_commits":%s},' \
    "$(jopt "$upstream")" "$(jbool $up_gone)" "${ahead:-null}" "${behind:-null}" "$(printf '%s\n' "$behind_list" | jlines)"
  printf '"base":{"ref":%s,"commit_count":%s,"merged":%s,"commits":%s},' \
    "$(jopt "$base")" "$commit_count" "$merged" "$(printf '%s\n' "$commits" | jlines)"
  printf '"published":%s,"unpushed":{"count":%s,"commits":%s},' \
    "$(jbool $published)" "$unpushed_count" "$(printf '%s\n' "$unpushed" | jlines)"
  printf '"dirty":'; tree_json "$root"
  printf ',"dirty_paths":{"staged_or_unstaged":%s,"untracked":%s,"ignored":%s},' \
    "$(paths_of '^[^?!]' | jlines)" "$(paths_of '^\?\? ' | jlines)" "$(paths_of '^!! ' | jlines)"
  printf '"stashes":%s,' "$(git stash list 2>/dev/null | count)"
  printf '"worktrees":'; worktree_json
  printf ',"branches":'; branch_json
  printf '}\n'
}
