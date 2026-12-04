#!/usr/bin/env bash
set -euo pipefail

OWNER=""
TARGET_BRANCH="master"
APPLY=false
REQUIRE_PR=true
APPROVALS=0
ENFORCE_ADMINS=true
FILTER_REGEX=""
STATUS_CHECKS=""

usage() {
  cat <<'EOF'
Usage: gh-protect-master.sh [options]
  --owner USER_OR_ORG     GitHub account or org (default: authenticated user)
  --branch NAME           Branch to protect (default: master)
  --only REGEX            Only process repos whose full name matches REGEX
  --allow-direct-ff       Disable PR requirement (matches integrator-gate.sh --mode direct)
  --approvals N           Required PR approvals when PRs are required (default: 0 for solo repos)
  --status-checks LIST    Comma-separated required CI status check contexts (e.g. "build,test")
  --no-enforce-admins     Allow repo admins to bypass rules (default: enforced for everyone)
  --apply                 Execute changes (omit for safe dry-run preview)
EOF
  exit 0
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --owner)
      [[ $# -ge 2 ]] || { echo "Missing value for --owner" >&2; exit 1; }
      OWNER="$2"; shift 2
      ;;
    --branch)
      [[ $# -ge 2 ]] || { echo "Missing value for --branch" >&2; exit 1; }
      TARGET_BRANCH="$2"; shift 2
      ;;
    --only)
      [[ $# -ge 2 ]] || { echo "Missing value for --only" >&2; exit 1; }
      FILTER_REGEX="$2"; shift 2
      ;;
    --allow-direct-ff) REQUIRE_PR=false; shift ;;
    --approvals)
      [[ $# -ge 2 ]] || { echo "Missing value for --approvals" >&2; exit 1; }
      APPROVALS="$2"; shift 2
      ;;
    --status-checks)
      [[ $# -ge 2 ]] || { echo "Missing value for --status-checks" >&2; exit 1; }
      STATUS_CHECKS="$2"; shift 2
      ;;
    --no-enforce-admins) ENFORCE_ADMINS=false; shift ;;
    --apply) APPLY=true; shift ;;
    -h|--help) usage ;;
    *) echo "Unknown option: $1" >&2; exit 1 ;;
  esac
done

[[ "$APPROVALS" =~ ^[0-9]+$ ]] || { echo "Error: --approvals must be a non-negative integer." >&2; exit 1; }

command -v gh >/dev/null || { echo "Error: gh CLI not installed." >&2; exit 1; }
command -v jq >/dev/null || { echo "Error: jq not installed." >&2; exit 1; }
gh auth status >/dev/null 2>&1 || { echo "Error: run 'gh auth login' first." >&2; exit 1; }

if [[ -z "$OWNER" ]]; then
  OWNER="$(gh api user --jq '.login')"
fi

# Build branch protection JSON payload cleanly via jq so types are strict booleans/nulls
if [[ -n "$STATUS_CHECKS" ]]; then
  CHECKS_JSON="$(printf '%s' "$STATUS_CHECKS" | jq -R 'split(",") | map(gsub("^\\s+|\\s+$";"")) | {strict: true, contexts: .}')"
else
  CHECKS_JSON="null"
fi

if [[ "$REQUIRE_PR" == true ]]; then
  PR_JSON="$(jq -n --argjson count "$APPROVALS" '{
    dismiss_stale_reviews: true,
    require_code_owner_reviews: false,
    required_approving_review_count: $count
  }')"
else
  PR_JSON="null"
fi

PROTECTION_PAYLOAD="$(jq -n \
  --argjson checks "$CHECKS_JSON" \
  --argjson pr "$PR_JSON" \
  --argjson enforce "$ENFORCE_ADMINS" \
  '{
    required_status_checks: $checks,
    enforce_admins: $enforce,
    required_pull_request_reviews: $pr,
    restrictions: null,
    required_linear_history: true,
    allow_force_pushes: false,
    allow_deletions: false,
    block_creations: false,
    required_conversation_resolution: true,
    lock_branch: false
  }')"

REPO_SETTINGS_PAYLOAD='{"allow_squash_merge":true,"allow_merge_commit":false,"allow_rebase_merge":true,"delete_branch_on_merge":true}'

echo "==> Owner: ${OWNER} | Target branch: ${TARGET_BRANCH} | Mode: $([[ "$APPLY" == true ]] && echo APPLY || echo DRY-RUN)"
echo "==> Policy: require_pr=${REQUIRE_PR} (approvals=${APPROVALS}), enforce_admins=${ENFORCE_ADMINS}, linear_history=true, force_push=false, deletions=false"
echo

protected=0
skipped=0
failed=0

while IFS=$'\t' read -r full_name default_branch is_archived is_fork is_private; do
  if [[ -n "$FILTER_REGEX" && ! "$full_name" =~ $FILTER_REGEX ]]; then
    continue
  fi
  if [[ "$is_archived" == "true" || "$is_fork" == "true" ]]; then
    echo "[SKIP] ${full_name} (archived=${is_archived}, fork=${is_fork})"
    ((++skipped))
    continue
  fi
  if [[ "$default_branch" != "$TARGET_BRANCH" ]]; then
    echo "[DRIFT] ${full_name} default branch is '${default_branch}' (expected '${TARGET_BRANCH}') - skipping"
    ((++skipped))
    continue
  fi

  if [[ "$APPLY" == false ]]; then
    echo "[DRY-RUN] Would protect ${full_name}:${TARGET_BRANCH} (private=${is_private})"
    ((++protected))
    continue
  fi

  # 1. Align repo merge strategy (squash/rebase only, auto-delete merged head branches)
  if ! gh api -X PATCH "repos/${full_name}" \
      -H "Accept: application/vnd.github+json" \
      --input - <<<"$REPO_SETTINGS_PAYLOAD" >/dev/null 2>&1; then
    echo "[WARN] ${full_name}: could not update merge settings"
  fi

  # 2. Apply branch protection rules
  if err_out="$(gh api -X PUT "repos/${full_name}/branches/${TARGET_BRANCH}/protection" \
      -H "Accept: application/vnd.github+json" \
      --input - <<<"$PROTECTION_PAYLOAD" 2>&1)"; then
    echo "[OK] Protected ${full_name}:${TARGET_BRANCH}"
    ((++protected))
  else
    if grep -qi "Upgrade to GitHub Pro" <<<"$err_out"; then
      echo "[SKIP-PLAN] ${full_name} is private and requires GitHub Pro/Team for branch protection"
      ((++skipped))
    else
      echo "[FAIL] ${full_name}: ${err_out}" >&2
      ((++failed))
    fi
  fi
done < <(
  gh repo list "$OWNER" --limit 500 \
    --json nameWithOwner,defaultBranchRef,isArchived,isFork,isPrivate \
    --jq '.[] | [.nameWithOwner, (.defaultBranchRef.name // "NONE"), (.isArchived|tostring), (.isFork|tostring), (.isPrivate|tostring)] | @tsv'
)

echo
echo "==> Summary: protected/planned=${protected} | skipped=${skipped} | failed=${failed}"
