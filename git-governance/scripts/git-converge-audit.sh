#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="${REPOS_ROOT:-${HOME}/repos}"
BACKUP_DIR="${HOME}/git-pre-converge-backups"
CREATE_BUNDLES=false
APPLY_SAFE_CONFIG=false
CLEANUP_MERGED=false
STAMP="$(date +%Y%m%d-%H%M%S)"

usage() {
  cat <<EOF
Usage: $(basename "$0") [options]
  --root DIR            Parent directory containing Git repos (default: \$REPOS_ROOT or ~/repos)
  --backup-dir DIR      Directory for offline .bundle backups and audit logs
  --apply-safe-config   Set global 90-day gc.pruneExpire and safe pull/fetch defaults
  --create-bundles      Create and verify full --all .bundle backups for every repo
  --cleanup-merged      Safe-delete merged local branches (-d only) and prune remote-tracking refs
EOF
  exit 0
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --root)
      [[ $# -ge 2 ]] || { echo "Missing value for --root" >&2; exit 1; }
      ROOT_DIR="$2"; shift 2
      ;;
    --backup-dir)
      [[ $# -ge 2 ]] || { echo "Missing value for --backup-dir" >&2; exit 1; }
      BACKUP_DIR="$2"; shift 2
      ;;
    --create-bundles) CREATE_BUNDLES=true; shift ;;
    --apply-safe-config) APPLY_SAFE_CONFIG=true; shift ;;
    --cleanup-merged) CLEANUP_MERGED=true; shift ;;
    -h|--help) usage ;;
    *) echo "Unknown option: $1" >&2; exit 1 ;;
  esac
done

mkdir -p "$BACKUP_DIR"
REPORT_FILE="${BACKUP_DIR}/audit-report-${STAMP}.log"
exec > >(tee -a "$REPORT_FILE") 2>&1

if [[ "$APPLY_SAFE_CONFIG" == true ]]; then
  echo "==> Applying global Git safety defaults..."
  git config --global gc.pruneExpire 90.days.ago
  git config --global gc.reflogExpire 180.days.ago
  git config --global gc.reflogExpireUnreachable 90.days.ago
  git config --global pull.ff only
  git config --global fetch.prune false
  git config --global core.autocrlf input
  echo "    Done."
fi

echo "==> Scanning primary Git repositories under: $ROOT_DIR"
echo "==> Report file: $REPORT_FILE"
echo

# -type d matches primary clones and skips linked worktrees (whose .git is a file)
while IFS= read -r -d '' gitdir; do
  repo="$(dirname "$gitdir")"
  name="$(basename "$repo")"
  if [[ "$name" == "root" ]]; then
    name="$(basename "$(dirname "$repo")")"
  fi
  echo "============================================================"
  echo "REPO: $name ($repo)"

  if ! git -C "$repo" rev-parse --verify HEAD >/dev/null 2>&1; then
    echo "  [SKIP] Empty repository (no commits yet)."
    continue
  fi

  # Determine canonical trunk (prefer origin/HEAD, then main, then master)
  sym="$(git -C "$repo" symbolic-ref refs/remotes/origin/HEAD 2>/dev/null || true)"
  if [[ -n "$sym" ]]; then
    trunk="${sym#refs/remotes/origin/}"
  elif git -C "$repo" show-ref --verify --quiet refs/heads/main; then
    trunk="main"
  elif git -C "$repo" show-ref --verify --quiet refs/heads/master; then
    trunk="master"
  else
    trunk="$(git -C "$repo" symbolic-ref --short HEAD 2>/dev/null || echo 'HEAD')"
  fi

  # Fetch all remotes without pruning refs yet
  git -C "$repo" fetch --all --tags --quiet 2>/dev/null || echo "  [WARN] Remote fetch failed or no remote configured."

  current_branch="$(git -C "$repo" symbolic-ref --short HEAD 2>/dev/null || echo 'DETACHED')"
  dirty_count="$(git -C "$repo" status --porcelain | wc -l | tr -d ' ')"
  stash_count="$(git -C "$repo" stash list | wc -l | tr -d ' ')"
  worktree_count="$(git -C "$repo" worktree list --porcelain | grep -c '^worktree ' || true)"

  echo "  Trunk: $trunk | Current: $current_branch | Dirty files: $dirty_count | Stashes: $stash_count | Worktrees: $worktree_count"

  if [[ "$worktree_count" -gt 1 ]]; then
    echo "  Worktrees:"
    git -C "$repo" worktree list | sed 's/^/    /'
  fi

  if git -C "$repo" show-ref --verify --quiet "refs/remotes/origin/${trunk}"; then
    read -r ahead behind < <(git -C "$repo" rev-list --left-right --count "${trunk}...origin/${trunk}")
    echo "  Sync ($trunk vs origin/$trunk): ahead=${ahead}, behind=${behind}"
    unmerged_target="origin/${trunk}"
  else
    echo "  Sync: no origin/${trunk} ref found."
    unmerged_target="$trunk"
  fi

  unmerged="$(git -C "$repo" branch -a --no-merged "$unmerged_target" | sed 's/^/    /' || true)"
  if [[ -n "$unmerged" ]]; then
    echo "  [ACTION NEEDED] Unmerged branches (vs $unmerged_target):"
    echo "$unmerged"
  else
    echo "  Unmerged branches: none"
  fi

  # Exclude current (*), active worktree (+), master, and main
  merged_local="$(git -C "$repo" branch --merged "$trunk" | grep -vE '^(\*|\+)' | sed 's/^[[:space:]]*//' | grep -vE '^(master|main)$' || true)"
  if [[ -n "$merged_local" ]]; then
    echo "  Safe-to-prune local branches (already merged into $trunk):"
    echo "$merged_local" | sed 's/^/    /'
  fi

  if [[ "$CREATE_BUNDLES" == true ]]; then
    bundle_path="${BACKUP_DIR}/${name}-${STAMP}.bundle"
    git -C "$repo" bundle create "$bundle_path" --all --quiet
    if git -C "$repo" bundle verify "$bundle_path" >/dev/null 2>&1; then
      echo "  [BACKUP OK] Verified bundle: $bundle_path"
    else
      echo "  [BACKUP ERROR] Bundle verification failed: $bundle_path"
    fi
  fi

  if [[ "$CLEANUP_MERGED" == true ]]; then
    if [[ -n "$merged_local" ]]; then
      while IFS= read -r branch; do
        [[ -z "$branch" ]] && continue
        echo "  [CLEANUP] git branch -d $branch"
        git -C "$repo" branch -d "$branch"
      done <<< "$merged_local"
    fi
    echo "  [CLEANUP] Pruning stale remote-tracking refs (git fetch --prune; object store untouched)"
    git -C "$repo" fetch origin --prune --quiet 2>/dev/null || true
  fi
done < <(find "$ROOT_DIR" -maxdepth 4 -name ".git" -type d -print0)

echo
echo "==> Audit complete. Review $REPORT_FILE before running any merges or cleanup."
