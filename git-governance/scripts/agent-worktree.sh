#!/usr/bin/env bash
set -euo pipefail

GIT_BIN="${AGENT_GIT_REAL_BIN:-git}"
WORKTREE_BASE="${AGENT_WORKTREE_ROOT:-}"
LOCK_DIR="${XDG_RUNTIME_DIR:-/tmp}/agent-git-locks"
mkdir -p "$LOCK_DIR"

usage() {
  cat <<'EOF'
Usage:
  agent-worktree.sh spawn <repo-path> <role> <task-id> [trunk]
  agent-worktree.sh list <repo-path>
  agent-worktree.sh teardown <repo-path> <worktree-path> [--pr <number>] [--trunk <branch>]
  agent-worktree.sh archive-teardown <repo-path> <worktree-path>
EOF
  exit 1
}

sanitize() {
  echo "$1" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9._-]+/-/g; s/^-+|-+$//g'
}

repo_lock_file() {
  local repo_real
  repo_real="$(realpath "$1")"
  local hash
  hash="$(printf '%s' "$repo_real" | sha256sum | awk '{print $1}')"
  echo "${LOCK_DIR}/${hash}.lock"
}

detect_trunk() {
  local repo_path="$1"
  local sym=""
  sym="$("$GIT_BIN" -C "$repo_path" symbolic-ref refs/remotes/origin/HEAD 2>/dev/null || true)"
  if [[ -n "$sym" ]]; then
    echo "${sym#refs/remotes/origin/}"
    return 0
  fi
  if "$GIT_BIN" -C "$repo_path" show-ref --verify --quiet refs/remotes/origin/main; then
    echo "main"
  elif "$GIT_BIN" -C "$repo_path" show-ref --verify --quiet refs/remotes/origin/master; then
    echo "master"
  elif "$GIT_BIN" -C "$repo_path" show-ref --verify --quiet refs/heads/main; then
    echo "main"
  else
    echo "master"
  fi
}

cmd_spawn() {
  [[ $# -ge 3 ]] || usage
  local repo_path="$1"
  local role
  role="$(sanitize "$2")"
  local task_id
  task_id="$(sanitize "$3")"
  local trunk="${4:-}"

  [[ -d "${repo_path}/.git" ]] || { echo "Error: primary git clone required at ${repo_path}" >&2; exit 2; }
  [[ -n "$role" && -n "$task_id" ]] || { echo "Error: invalid role or task-id" >&2; exit 2; }

  local repo_real repo_name branch wt_path lock_file base_sha
  repo_real="$(realpath "$repo_path")"
  if [[ -z "$trunk" ]]; then
    trunk="$(detect_trunk "$repo_real")"
  fi

  branch="agent/${role}/${task_id}"
  if [[ -n "$WORKTREE_BASE" ]]; then
    repo_name="$(basename "$repo_real")"
    if [[ "$repo_name" == "root" ]]; then
      repo_name="$(basename "$(dirname "$repo_real")")"
    fi
    wt_path="${WORKTREE_BASE%/}/${repo_name}/${role}-${task_id}"
  elif [[ "$(basename "$repo_real")" == "root" ]]; then
    repo_name="$(basename "$(dirname "$repo_real")")"
    wt_path="$(dirname "$repo_real")/${role}-${task_id}"
  else
    repo_name="$(basename "$repo_real")"
    wt_path="$(dirname "$repo_real")/${repo_name}-${role}-${task_id}"
  fi

  lock_file="$(repo_lock_file "$repo_real")"
  mkdir -p "$(dirname "$wt_path")"

  exec 9>"$lock_file"
  flock -w 60 9 || { echo "Error: timed out waiting for repo lock on ${repo_name}" >&2; exit 3; }

  "$GIT_BIN" -C "$repo_real" fetch origin "$trunk" --quiet

  if "$GIT_BIN" -C "$repo_real" show-ref --verify --quiet "refs/heads/${branch}"; then
    echo "Error: branch '${branch}' already exists. Pick a new task-id or inspect existing work." >&2
    exit 4
  fi
  if [[ -e "$wt_path" ]]; then
    echo "Error: worktree path '${wt_path}' already exists." >&2
    exit 4
  fi

  base_sha="$("$GIT_BIN" -C "$repo_real" rev-parse "origin/${trunk}")"
  "$GIT_BIN" -C "$repo_real" worktree add -b "$branch" "$wt_path" "origin/${trunk}" >&2

  # Emit structured JSON for orchestrator and tool-gateway consumers
  printf '{"repo":"%s","branch":"%s","worktree":"%s","base_ref":"origin/%s","base_sha":"%s"}\n' \
    "$repo_name" "$branch" "$wt_path" "$trunk" "$base_sha"
}

cmd_list() {
  [[ $# -ge 1 ]] || usage
  "$GIT_BIN" -C "$1" worktree list --porcelain
}

verify_safe_to_remove() {
  local repo_path="$1"
  local wt_path="$2"
  local trunk="$3"
  local pr_num="$4"

  if [[ -n "$("$GIT_BIN" -C "$wt_path" status --porcelain)" ]]; then
    echo "Refused: worktree '${wt_path}' has uncommitted or untracked files." >&2
    exit 5
  fi

  local head_sha
  head_sha="$("$GIT_BIN" -C "$wt_path" rev-parse HEAD)"

  "$GIT_BIN" -C "$repo_path" fetch origin "$trunk" --tags --quiet

  # 1. Direct ancestor of origin/trunk
  if "$GIT_BIN" -C "$repo_path" merge-base --is-ancestor "$head_sha" "origin/${trunk}"; then
    return 0
  fi

  # 2. Anchored by an immutable archive/* tag
  if "$GIT_BIN" -C "$repo_path" tag --list 'archive/*' --contains "$head_sha" | grep -q .; then
    return 0
  fi

  # 3. Verified squash-merged GitHub PR matching this exact HEAD SHA
  if [[ -n "$pr_num" ]]; then
    command -v gh >/dev/null || { echo "Error: gh CLI is required to verify --pr ${pr_num}" >&2; exit 2; }
    local repo_url pr_state pr_head
    repo_url="$("$GIT_BIN" -C "$repo_path" remote get-url origin)"
    pr_state="$(gh -R "$repo_url" pr view "$pr_num" --json state --jq '.state')"
    pr_head="$(gh -R "$repo_url" pr view "$pr_num" --json headRefOid --jq '.headRefOid')"
    if [[ "$pr_state" == "MERGED" && "$pr_head" == "$head_sha" ]]; then
      return 0
    fi
    echo "Refused: PR #${pr_num} state=${pr_state}, head=${pr_head} does not match worktree HEAD=${head_sha}." >&2
    exit 6
  fi

  echo "Refused: HEAD (${head_sha}) is not reachable from origin/${trunk} or any archive/* tag. Pass --pr <num> for squash merges, or use archive-teardown." >&2
  exit 6
}

cmd_teardown() {
  [[ $# -ge 2 ]] || usage
  local repo_path="$1"
  local wt_path="$2"
  shift 2

  local trunk=""
  local pr_num=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --trunk)
        [[ $# -ge 2 ]] || usage
        trunk="$2"; shift 2
        ;;
      --pr)
        [[ $# -ge 2 ]] || usage
        pr_num="$2"; shift 2
        ;;
      *) usage ;;
    esac
  done

  if [[ -z "$trunk" ]]; then
    trunk="$(detect_trunk "$repo_path")"
  fi

  local branch lock_file
  branch="$("$GIT_BIN" -C "$wt_path" symbolic-ref --short HEAD 2>/dev/null || true)"
  lock_file="$(repo_lock_file "$repo_path")"

  exec 9>"$lock_file"
  flock -w 60 9

  verify_safe_to_remove "$repo_path" "$wt_path" "$trunk" "$pr_num"

  # Omit --force intentionally so Git double-checks cleanliness
  "$GIT_BIN" -C "$repo_path" worktree remove "$wt_path"
  "$GIT_BIN" -C "$repo_path" worktree prune

  # Safe-delete local branch if directly merged; remove verified squash-merged ref when --pr matches
  if [[ -n "$branch" && "$branch" =~ ^agent/ ]]; then
    if "$GIT_BIN" -C "$repo_path" branch -d "$branch" 2>/dev/null; then
      echo "Removed worktree and merged local branch '${branch}'."
    elif [[ -n "$pr_num" ]]; then
      "$GIT_BIN" -C "$repo_path" update-ref -d "refs/heads/${branch}"
      echo "Removed worktree and verified squash-merged local ref '${branch}' (PR #${pr_num})."
    fi
  fi
}

cmd_archive_teardown() {
  [[ $# -ge 2 ]] || usage
  local repo_path="$1"
  local wt_path="$2"
  local stamp branch tag_name lock_file
  stamp="$(date +%Y%m%d-%H%M%S)"
  branch="$("$GIT_BIN" -C "$wt_path" symbolic-ref --short HEAD 2>/dev/null || echo 'detached')"
  tag_name="archive/$(sanitize "$branch")-${stamp}"
  lock_file="$(repo_lock_file "$repo_path")"

  exec 9>"$lock_file"
  flock -w 60 9

  if [[ -n "$("$GIT_BIN" -C "$wt_path" status --porcelain)" ]]; then
    echo "Refused: commit or rescue dirty files in '${wt_path}' before archiving." >&2
    exit 5
  fi

  local head_sha
  head_sha="$("$GIT_BIN" -C "$wt_path" rev-parse HEAD)"
  "$GIT_BIN" -C "$repo_path" tag "$tag_name" "$head_sha"
  "$GIT_BIN" -C "$repo_path" push origin "$tag_name"

  "$GIT_BIN" -C "$repo_path" worktree remove "$wt_path"
  "$GIT_BIN" -C "$repo_path" worktree prune
  if [[ "$branch" =~ ^agent/ ]]; then
    "$GIT_BIN" -C "$repo_path" update-ref -d "refs/heads/${branch}"
  fi
  echo "Archived ${head_sha} at tag '${tag_name}' and removed worktree."
}

[[ $# -ge 1 ]] || usage
subcmd="$1"; shift
case "$subcmd" in
  spawn) cmd_spawn "$@" ;;
  list) cmd_list "$@" ;;
  teardown) cmd_teardown "$@" ;;
  archive-teardown) cmd_archive_teardown "$@" ;;
  *) usage ;;
esac
