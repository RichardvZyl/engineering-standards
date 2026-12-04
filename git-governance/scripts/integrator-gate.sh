#!/usr/bin/env bash
set -euo pipefail

GIT_BIN="${AGENT_GIT_REAL_BIN:-git}"
LOCK_DIR="${XDG_RUNTIME_DIR:-/tmp}/agent-git-locks"
LOG_FILE="${INTEGRATOR_LOG:-${HOME}/.local/state/integrator-gate.log}"
mkdir -p "$LOCK_DIR" "$(dirname "$LOG_FILE")"

REPO_PATH=""
BRANCH=""
TRUNK=""
MODE="pr"
VERIFY_CMD=""
AUTO_MERGE=false
PR_TITLE=""

usage() {
  cat <<'EOF'
Usage: integrator-gate.sh --repo <path> --branch <agent/role/task> --verify-cmd "<cmd>" [options]
  --repo DIR          Primary clone path on the integration host
  --branch REF        Agent branch to integrate (must match agent/*/*)
  --verify-cmd CMD    Mandatory build/test command run on rebased code (e.g. "dotnet test")
  --trunk BRANCH      Target trunk branch (default: auto-detect origin/HEAD, else main/master)
  --mode pr|direct    pr = push rebased branch + gh pr squash-merge (default); direct = ff push to trunk
  --auto-merge        With --mode pr, pass --auto to wait for Cloud CI status checks
  --title TEXT        Optional PR / squash commit title
EOF
  exit 1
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

while [[ $# -gt 0 ]]; do
  case "$1" in
    --repo)
      [[ $# -ge 2 ]] || usage
      REPO_PATH="$2"; shift 2
      ;;
    --branch)
      [[ $# -ge 2 ]] || usage
      BRANCH="$2"; shift 2
      ;;
    --verify-cmd)
      [[ $# -ge 2 ]] || usage
      VERIFY_CMD="$2"; shift 2
      ;;
    --trunk)
      [[ $# -ge 2 ]] || usage
      TRUNK="$2"; shift 2
      ;;
    --mode)
      [[ $# -ge 2 ]] || usage
      MODE="$2"; shift 2
      ;;
    --auto-merge) AUTO_MERGE=true; shift ;;
    --title)
      [[ $# -ge 2 ]] || usage
      PR_TITLE="$2"; shift 2
      ;;
    -h|--help) usage ;;
    *) echo "Unknown option: $1" >&2; usage ;;
  esac
done

[[ -n "$REPO_PATH" && -n "$BRANCH" && -n "$VERIFY_CMD" ]] || usage
[[ -d "${REPO_PATH}/.git" ]] || { echo "Error: primary clone required at ${REPO_PATH}" >&2; exit 2; }
[[ "$BRANCH" =~ ^agent/[a-zA-Z0-9._-]+/[a-zA-Z0-9._-]+$ ]] || {
  echo "Error: branch '${BRANCH}' must match agent/<role>/<task-id>" >&2; exit 2;
}
[[ "$MODE" == "pr" || "$MODE" == "direct" ]] || { echo "Error: --mode must be pr or direct" >&2; exit 2; }

if [[ "$MODE" == "pr" ]]; then
  command -v gh >/dev/null || { echo "Error: gh CLI is required for --mode pr" >&2; exit 2; }
  gh auth status >/dev/null 2>&1 || { echo "Error: gh CLI is not authenticated" >&2; exit 2; }
fi

REPO_REAL="$(realpath "$REPO_PATH")"
REPO_NAME="$(basename "$REPO_REAL")"
if [[ "$REPO_NAME" == "root" ]]; then
  REPO_NAME="$(basename "$(dirname "$REPO_REAL")")"
fi
LOCK_HASH="$(printf '%s' "$REPO_REAL" | sha256sum | awk '{print $1}')"
LOCK_FILE="${LOCK_DIR}/${LOCK_HASH}-integrate.lock"

log_event() {
  printf '%s | repo=%s | branch=%s | mode=%s | %s\n' \
    "$(date -Iseconds)" "$REPO_NAME" "$BRANCH" "$MODE" "$1" | tee -a "$LOG_FILE"
}

# Exclusive per-repo serialization: only one merge gate runs at a time
exec 8>"$LOCK_FILE"
flock -w 300 8 || { echo "Error: timed out waiting for integration queue lock on ${REPO_NAME}" >&2; exit 3; }

TMP_WT="$(mktemp -d "/tmp/integrator-${REPO_NAME}-XXXXXX")"
cleanup() {
  if [[ -d "$TMP_WT" ]]; then
    "$GIT_BIN" -C "$REPO_REAL" worktree remove --force "$TMP_WT" >/dev/null 2>&1 || rm -rf "$TMP_WT"
    "$GIT_BIN" -C "$REPO_REAL" worktree prune >/dev/null 2>&1 || true
  fi
}
trap cleanup EXIT

"$GIT_BIN" -C "$REPO_REAL" fetch origin --quiet

if [[ -z "$TRUNK" ]]; then
  TRUNK="$(detect_trunk "$REPO_REAL")"
fi

# Resolve source ref (prefer pushed origin branch so cloud & host stay aligned)
REMOTE_REF="refs/remotes/origin/${BRANCH}"
if "$GIT_BIN" -C "$REPO_REAL" show-ref --verify --quiet "$REMOTE_REF"; then
  SOURCE_SHA="$("$GIT_BIN" -C "$REPO_REAL" rev-parse "$REMOTE_REF")"
  EXPECTED_REMOTE_SHA="$SOURCE_SHA"
elif "$GIT_BIN" -C "$REPO_REAL" show-ref --verify --quiet "refs/heads/${BRANCH}"; then
  SOURCE_SHA="$("$GIT_BIN" -C "$REPO_REAL" rev-parse "refs/heads/${BRANCH}")"
  EXPECTED_REMOTE_SHA=""
else
  log_event "FAILED | reason=branch_not_found"
  exit 4
fi

BASE_SHA="$("$GIT_BIN" -C "$REPO_REAL" rev-parse "origin/${TRUNK}")"
COMMIT_COUNT="$("$GIT_BIN" -C "$REPO_REAL" rev-list --count "${BASE_SHA}..${SOURCE_SHA}")"
if [[ "$COMMIT_COUNT" -eq 0 ]]; then
  log_event "SKIPPED | reason=no_commits_ahead_of_origin_${TRUNK}"
  exit 0
fi

# Spawn ephemeral detached worktree at the agent's tip and rebase onto latest origin/trunk
"$GIT_BIN" -C "$REPO_REAL" worktree add --detach "$TMP_WT" "$SOURCE_SHA" --quiet

if ! "$GIT_BIN" -C "$TMP_WT" rebase "origin/${TRUNK}" --quiet; then
  "$GIT_BIN" -C "$TMP_WT" rebase --abort >/dev/null 2>&1 || true
  log_event "CONFLICT | base=${BASE_SHA} | source=${SOURCE_SHA} | action=return_to_agent"
  echo "Rebase conflict against origin/${TRUNK}. Return branch '${BRANCH}' to agent for resolution." >&2
  exit 10
fi

REBASED_SHA="$("$GIT_BIN" -C "$TMP_WT" rev-parse HEAD)"

# Execute mandatory verification gate inside the rebased worktree
log_event "VERIFY_START | rebased_sha=${REBASED_SHA} | cmd=${VERIFY_CMD}"
if ! (cd "$TMP_WT" && bash -c "$VERIFY_CMD"); then
  log_event "VERIFY_FAILED | rebased_sha=${REBASED_SHA}"
  echo "Verification gate failed for '${BRANCH}'. Integration aborted." >&2
  exit 11
fi
log_event "VERIFY_PASSED | rebased_sha=${REBASED_SHA}"

TITLE="${PR_TITLE:-Integrate ${BRANCH} (${COMMIT_COUNT} commits)}"

if [[ "$MODE" == "pr" ]]; then
  # Lease-protected push: fails safely if agent pushed new commits during verification
  if [[ -n "$EXPECTED_REMOTE_SHA" ]]; then
    "$GIT_BIN" -C "$TMP_WT" push --force-with-lease="refs/heads/${BRANCH}:${EXPECTED_REMOTE_SHA}" origin "HEAD:refs/heads/${BRANCH}"
  else
    "$GIT_BIN" -C "$TMP_WT" push origin "HEAD:refs/heads/${BRANCH}"
  fi

  REPO_URL="$("$GIT_BIN" -C "$REPO_REAL" remote get-url origin)"
  PR_NUM="$(gh -R "$REPO_URL" pr list --head "$BRANCH" --state open --json number --jq '.[0].number // empty')"

  if [[ -z "$PR_NUM" ]]; then
    PR_BODY="$(printf 'Automated single-integrator gate verified on the integration host.\n\n- Base: `%s`\n- Rebased HEAD: `%s`\n- Verify command: `%s`' \
      "$BASE_SHA" "$REBASED_SHA" "$VERIFY_CMD")"
    PR_URL="$(gh -R "$REPO_URL" pr create \
      --base "$TRUNK" \
      --head "$BRANCH" \
      --title "$TITLE" \
      --body "$PR_BODY")"
    PR_NUM="${PR_URL##*/}"
  fi

  MERGE_FLAGS=(--squash --delete-branch)
  if [[ "$AUTO_MERGE" == true ]]; then
    MERGE_FLAGS+=(--auto)
  fi

  gh -R "$REPO_URL" pr merge "$PR_NUM" "${MERGE_FLAGS[@]}"
  "$GIT_BIN" -C "$REPO_REAL" fetch origin "$TRUNK" --quiet
  log_event "MERGED_PR | pr=#${PR_NUM} | rebased_sha=${REBASED_SHA}"
  printf '{"status":"merged","mode":"pr","pr":%s,"branch":"%s","rebased_sha":"%s"}\n' \
    "$PR_NUM" "$BRANCH" "$REBASED_SHA"
else
  # Direct fast-forward push using lease against the exact origin/trunk SHA verified above
  "$GIT_BIN" -C "$TMP_WT" push --force-with-lease="refs/heads/${TRUNK}:${BASE_SHA}" origin "HEAD:refs/heads/${TRUNK}"
  "$GIT_BIN" -C "$REPO_REAL" fetch origin "$TRUNK" --quiet
  if [[ -n "$EXPECTED_REMOTE_SHA" ]]; then
    "$GIT_BIN" -C "$REPO_REAL" push origin --delete "$BRANCH" >/dev/null 2>&1 || true
  fi
  log_event "MERGED_DIRECT | trunk_sha=${REBASED_SHA}"
  printf '{"status":"merged","mode":"direct","branch":"%s","trunk_sha":"%s"}\n' \
    "$BRANCH" "$REBASED_SHA"
fi
