#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="${REPOS_ROOT:-${HOME}/repos}"
SINGLE_REPO=""
FILTER_REGEX=""
MODE="audit"
ARCHIVE_PATTERN='^(wip-|.*-dirty-.*|rescue/)'
DELETE_REMOTE=false
NO_PUSH=false
APPLY=false
LOG_DIR="${HOME}/git-pre-converge-backups"
STAMP="$(date +%Y%m%d-%H%M%S)"

usage() {
  cat <<'EOF'
Usage: git-legacy-converge.sh [options]

Safe, dry-run-by-default legacy repository convergence helper.
Never runs git prune, git reset --hard, git clean -f, or git branch -D.

Options:
  --root DIR                Parent directory containing primary Git clones (default: $REPOS_ROOT or ~/repos)
  --repo DIR                Target a single primary clone instead of scanning --root
  --only REGEX              Only process repos whose name matches REGEX
  --mode MODE               One of: audit (default), rescue, archive-wip, prune-merged
  --archive-pattern REGEX   Branch name regex for archive-wip mode (default: ^(wip-|.*-dirty-.*|rescue/))
  --delete-remote           With --mode prune-merged --apply, also delete already-merged origin branches
  --no-push                 With rescue or archive-wip, keep rescue branches / archive tags local only
  --apply                   Execute mutations (omit for safe dry-run preview)
  --log-dir DIR             Directory for convergence logs (default: ~/git-pre-converge-backups)
  -h, --help                Show this help text
EOF
  exit 0
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --root)
      [[ $# -ge 2 ]] || { echo "Missing value for --root" >&2; exit 1; }
      ROOT_DIR="$2"; shift 2
      ;;
    --repo)
      [[ $# -ge 2 ]] || { echo "Missing value for --repo" >&2; exit 1; }
      SINGLE_REPO="$2"; shift 2
      ;;
    --only)
      [[ $# -ge 2 ]] || { echo "Missing value for --only" >&2; exit 1; }
      FILTER_REGEX="$2"; shift 2
      ;;
    --mode)
      [[ $# -ge 2 ]] || { echo "Missing value for --mode" >&2; exit 1; }
      MODE="$2"; shift 2
      ;;
    --archive-pattern)
      [[ $# -ge 2 ]] || { echo "Missing value for --archive-pattern" >&2; exit 1; }
      ARCHIVE_PATTERN="$2"; shift 2
      ;;
    --delete-remote) DELETE_REMOTE=true; shift ;;
    --no-push) NO_PUSH=true; shift ;;
    --apply) APPLY=true; shift ;;
    --log-dir)
      [[ $# -ge 2 ]] || { echo "Missing value for --log-dir" >&2; exit 1; }
      LOG_DIR="$2"; shift 2
      ;;
    -h|--help) usage ;;
    *) echo "Unknown option: $1" >&2; exit 1 ;;
  esac
done

case "$MODE" in
  audit|rescue|archive-wip|prune-merged) ;;
  *) echo "Error: --mode must be one of: audit, rescue, archive-wip, prune-merged" >&2; exit 1 ;;
esac

mkdir -p "$LOG_DIR"
LOG_FILE="${LOG_DIR}/legacy-converge-${MODE}-${STAMP}.log"
exec > >(tee -a "$LOG_FILE") 2>&1

sanitize() {
  echo "$1" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9._-]+/-/g; s/^-+|-+$//g'
}

resolve_repo_name() {
  local repo_path="$1"
  local leaf
  leaf="$(basename "$repo_path")"
  if [[ "$leaf" == "root" ]]; then
    basename "$(dirname "$repo_path")"
  else
    echo "$leaf"
  fi
}

detect_trunk() {
  local repo="$1"
  local origin_head
  origin_head="$(git -C "$repo" symbolic-ref --quiet refs/remotes/origin/HEAD 2>/dev/null || true)"
  if [[ -n "$origin_head" ]]; then
    echo "${origin_head#refs/remotes/origin/}"
  elif git -C "$repo" show-ref --verify --quiet refs/heads/main; then
    echo "main"
  elif git -C "$repo" show-ref --verify --quiet refs/heads/master; then
    echo "master"
  else
    git -C "$repo" symbolic-ref --short HEAD 2>/dev/null || echo "HEAD"
  fi
}

list_worktrees() {
  local repo="$1"
  git -C "$repo" worktree list --porcelain | awk '/^worktree /{sub(/^worktree /, ""); print}'
}

run_audit() {
  local repo="$1" trunk="$2" target="$3"
  local wt_path dirty_count stash_count

  echo "  Worktrees:"
  while IFS= read -r wt_path; do
    [[ -z "$wt_path" ]] && continue
    local wt_branch
    wt_branch="$(git -C "$wt_path" symbolic-ref --short HEAD 2>/dev/null || echo 'DETACHED')"
    dirty_count="$(git -C "$wt_path" status --porcelain | wc -l | tr -d ' ')"
    echo "    - ${wt_path} [branch=${wt_branch}, dirty=${dirty_count}]"
  done < <(list_worktrees "$repo")

  stash_count="$(git -C "$repo" stash list | wc -l | tr -d ' ')"
  echo "  Stashes: ${stash_count}"
  if [[ "$stash_count" -gt 0 ]]; then
    git -C "$repo" stash list | sed 's/^/    /'
  fi

  echo "  Unmerged branches (vs ${target}):"
  local found_unmerged=0
  while IFS= read -r ref; do
    [[ -z "$ref" ]] && continue
    [[ "$ref" == "origin" || "$ref" == "origin/HEAD" || "$ref" == "$trunk" || "$ref" == "origin/${trunk}" ]] && continue
    ((++found_unmerged))
    local short_name="${ref#origin/}"
    local tag_label="REVIEW-FOR-MERGE"
    if [[ "$short_name" =~ $ARCHIVE_PATTERN ]]; then
      tag_label="ARCHIVE-CANDIDATE"
    fi
    local commit_cnt
    commit_cnt="$(git -C "$repo" rev-list --count "${target}..${ref}" 2>/dev/null || echo 0)"
    echo "    [${tag_label}] ${ref} (${commit_cnt} commits ahead of ${target})"
    git -C "$repo" log --oneline -n 10 "${target}..${ref}" | sed 's/^/      /'
    git -C "$repo" diff --stat "${target}...${ref}" | tail -n 12 | sed 's/^/      /'
  done < <(git -C "$repo" for-each-ref --format='%(refname:short)' --no-merged="$target" refs/heads refs/remotes/origin)

  if [[ "$found_unmerged" -eq 0 ]]; then
    echo "    none"
  fi
}

run_rescue() {
  local repo="$1" name="$2"
  local wt_path

  # 1. Rescue dirty linked worktrees (never mutate base checkout root/ per Standard 10)
  while IFS= read -r wt_path; do
    [[ -z "$wt_path" ]] && continue
    local dirty_count
    dirty_count="$(git -C "$wt_path" status --porcelain | wc -l | tr -d ' ')"
    if [[ "$dirty_count" -eq 0 ]]; then
      continue
    fi

    if [[ "$(basename "$wt_path")" == "root" ]]; then
      echo "  [WARN-ROOT-DIRTY] Base checkout '${wt_path}' has ${dirty_count} dirty entries; skipping checkout inside root/ per Standard 10."
      continue
    fi

    local wt_slug rescue_branch
    wt_slug="$(sanitize "$(basename "$wt_path")")"
    rescue_branch="rescue/${wt_slug}-${STAMP}"

    if [[ "$APPLY" == false ]]; then
      echo "  [DRY-RUN] Dirty worktree (${dirty_count} entries): ${wt_path} -> would commit to '${rescue_branch}'"
    else
      echo "  [RESCUE] Committing ${dirty_count} dirty entries in '${wt_path}' to '${rescue_branch}'"
      git -C "$wt_path" checkout -b "$rescue_branch"
      git -C "$wt_path" add -A
      git -C "$wt_path" commit -m "wip: rescue dirty working tree (${wt_slug}) before convergence"
      if [[ "$NO_PUSH" == false ]] && git -C "$repo" remote get-url origin >/dev/null 2>&1; then
        git -C "$wt_path" push -u origin "$rescue_branch"
      fi
    fi
  done < <(list_worktrees "$repo")

  # 2. Snapshot stashes as durable branches (without dropping stash entries)
  local stash_count idx=0
  stash_count="$(git -C "$repo" stash list | wc -l | tr -d ' ')"
  while [[ $idx -lt $stash_count ]]; do
    local stash_branch="rescue/stash-${idx}-${STAMP}"
    local stash_sha
    stash_sha="$(git -C "$repo" rev-parse "stash@{${idx}}")"
    if [[ "$APPLY" == false ]]; then
      echo "  [DRY-RUN] Stash stash@{${idx}} (${stash_sha}) -> would branch '${stash_branch}'"
    else
      echo "  [RESCUE] Creating durable branch '${stash_branch}' from stash@{${idx}} (${stash_sha})"
      git -C "$repo" branch "$stash_branch" "$stash_sha"
      if [[ "$NO_PUSH" == false ]] && git -C "$repo" remote get-url origin >/dev/null 2>&1; then
        git -C "$repo" push origin "$stash_branch"
      fi
    fi
    ((++idx))
  done
}

run_archive_wip() {
  local repo="$1" trunk="$2" target="$3"
  local archived=0

  while IFS= read -r ref; do
    [[ -z "$ref" ]] && continue
    [[ "$ref" == "origin" || "$ref" == "origin/HEAD" || "$ref" == "$trunk" || "$ref" == "origin/${trunk}" ]] && continue

    local short_name="${ref#origin/}"
    if [[ ! "$short_name" =~ $ARCHIVE_PATTERN ]]; then
      continue
    fi

    local sha existing_tag tag_name
    sha="$(git -C "$repo" rev-parse "$ref")"
    existing_tag="$(git -C "$repo" tag --list 'archive/*' --contains "$sha" | head -n 1 || true)"
    if [[ -n "$existing_tag" ]]; then
      echo "  [ALREADY-ARCHIVED] ${ref} (${sha}) covered by '${existing_tag}'"
      continue
    fi

    tag_name="archive/$(sanitize "$short_name")-${STAMP}"
    if [[ "$APPLY" == false ]]; then
      echo "  [DRY-RUN] Would tag ${ref} (${sha}) as '${tag_name}'"
      ((++archived))
    else
      echo "  [ARCHIVE] Tagging ${ref} (${sha}) as '${tag_name}'"
      git -C "$repo" tag "$tag_name" "$sha"
      if [[ "$NO_PUSH" == false ]] && git -C "$repo" remote get-url origin >/dev/null 2>&1; then
        git -C "$repo" push origin "$tag_name"
      fi
      ((++archived))
    fi
  done < <(git -C "$repo" for-each-ref --format='%(refname:short)' --no-merged="$target" refs/heads refs/remotes/origin)

  if [[ "$archived" -eq 0 ]]; then
    echo "  No new WIP/dirty branches matched archive pattern '${ARCHIVE_PATTERN}'."
  fi
}

run_prune_merged() {
  local repo="$1" trunk="$2" target="$3"

  # 1. Safe-delete merged local branches (-d only, never -D)
  local merged_local
  merged_local="$(git -C "$repo" branch --merged "$target" | grep -vE '^(\*|\+)' | sed 's/^[[:space:]]*//' | grep -vE "^(master|main|fully-merged|${trunk})$" || true)"
  if [[ -n "$merged_local" ]]; then
    while IFS= read -r branch; do
      [[ -z "$branch" ]] && continue
      if [[ "$APPLY" == false ]]; then
        echo "  [DRY-RUN] Would safe-delete merged local branch: git branch -d ${branch}"
      else
        echo "  [PRUNE-LOCAL] git branch -d ${branch}"
        git -C "$repo" branch -d "$branch"
      fi
    done <<< "$merged_local"
  else
    echo "  Merged local branches to delete: none"
  fi

  # 2. Optional deletion of already-merged remote branches on origin
  if [[ "$DELETE_REMOTE" == true ]] && git -C "$repo" show-ref --verify --quiet "refs/remotes/origin/${trunk}"; then
    local merged_remote
    merged_remote="$(git -C "$repo" branch -r --merged "origin/${trunk}" | grep -v '->' | sed 's/^[[:space:]]*//' | grep '^origin/' | sed 's#^origin/##' | grep -vE "^(HEAD|master|main|fully-merged|${trunk})$" || true)"
    if [[ -n "$merged_remote" ]]; then
      while IFS= read -r rbranch; do
        [[ -z "$rbranch" ]] && continue
        if [[ "$APPLY" == false ]]; then
          echo "  [DRY-RUN] Would delete merged remote branch: git push origin --delete ${rbranch}"
        else
          echo "  [PRUNE-REMOTE] git push origin --delete ${rbranch}"
          git -C "$repo" push origin --delete "$rbranch"
        fi
      done <<< "$merged_remote"
    else
      echo "  Merged remote branches to delete: none"
    fi
  fi

  # 3. Safe tracking-pointer cleanup (NEVER git prune)
  if [[ "$APPLY" == false ]]; then
    echo "  [DRY-RUN] Would run: git fetch origin --prune (remote-tracking pointers only; object store untouched)"
  else
    echo "  [PRUNE-REFS] git fetch origin --prune (object store untouched)"
    git -C "$repo" fetch origin --prune --quiet 2>/dev/null || true
  fi
}

REPOS=()
if [[ -n "$SINGLE_REPO" ]]; then
  [[ -d "${SINGLE_REPO}/.git" ]] || { echo "Error: primary clone required at ${SINGLE_REPO}" >&2; exit 2; }
  REPOS+=("$(realpath "$SINGLE_REPO")")
else
  while IFS= read -r -d '' gitdir; do
    repo_path="$(dirname "$gitdir")"
    repo_name="$(resolve_repo_name "$repo_path")"
    if [[ -n "$FILTER_REGEX" && ! "$repo_name" =~ $FILTER_REGEX ]]; then
      continue
    fi
    REPOS+=("$repo_path")
  done < <(find "$ROOT_DIR" -maxdepth 4 -name ".git" -type d -print0)
fi

echo "==> Mode: ${MODE} | Action: $([[ "$APPLY" == true ]] && echo APPLY || echo DRY-RUN) | Repos: ${#REPOS[@]}"
echo "==> Log: ${LOG_FILE}"
echo

for repo in "${REPOS[@]+"${REPOS[@]}"}"; do
  name="$(resolve_repo_name "$repo")"
  echo "============================================================"
  echo "REPO: ${name} (${repo})"

  if ! git -C "$repo" rev-parse --verify HEAD >/dev/null 2>&1; then
    echo "  [SKIP] Empty repository (no commits yet)."
    continue
  fi

  git -C "$repo" fetch --all --tags --quiet 2>/dev/null || echo "  [WARN] Remote fetch failed or no remote configured."
  trunk="$(detect_trunk "$repo")"
  if git -C "$repo" show-ref --verify --quiet "refs/remotes/origin/${trunk}"; then
    target="origin/${trunk}"
  else
    target="$trunk"
  fi
  echo "  Default trunk: ${trunk} | Comparison target: ${target}"

  case "$MODE" in
    audit)        run_audit "$repo" "$trunk" "$target" ;;
    rescue)       run_rescue "$repo" "$name" ;;
    archive-wip)  run_archive_wip "$repo" "$trunk" "$target" ;;
    prune-merged) run_prune_merged "$repo" "$trunk" "$target" ;;
  esac
done

echo
echo "==> Completed mode '${MODE}'. Review ${LOG_FILE}."
