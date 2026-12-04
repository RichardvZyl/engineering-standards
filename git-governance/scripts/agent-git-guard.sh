#!/usr/bin/env bash
set -euo pipefail

resolve_real_git() {
  if [[ -n "${AGENT_GIT_REAL_BIN:-}" ]]; then
    if [[ -x "${AGENT_GIT_REAL_BIN}" ]]; then
      printf '%s\n' "${AGENT_GIT_REAL_BIN}"
      return 0
    fi
    return 1
  fi

  local self_real=""
  self_real="$(realpath "$0" 2>/dev/null || printf '%s' "$0")"

  local dir cand cand_real
  local -a path_dirs=()
  IFS=':' read -ra path_dirs <<< "${PATH:-}"
  for dir in "${path_dirs[@]}"; do
    [[ -n "$dir" ]] || continue
    for cand in "${dir%/}/git" "${dir%/}/git.exe"; do
      if [[ -f "$cand" && -x "$cand" ]]; then
        cand_real="$(realpath "$cand" 2>/dev/null || printf '%s' "$cand")"
        if [[ "$cand_real" != "$self_real" ]]; then
          printf '%s\n' "$cand"
          return 0
        fi
      fi
    done
  done
  return 1
}

LOG_FILE="${AGENT_GIT_GUARD_LOG:-${HOME}/.local/state/agent-git-guard.log}"
mkdir -p "$(dirname "$LOG_FILE")"

block() {
  local reason="$1"
  shift
  printf '%s | BLOCKED | agent=%s | pwd=%s | reason=%s | cmd=git %s\n' \
    "$(date -Iseconds)" "${AGENT_ROLE:-unknown}" "$PWD" "$reason" "$*" >> "$LOG_FILE"
  echo "[AGENT-GIT-GUARD] Blocked: $reason" >&2
  exit 126
}

REAL_GIT="$(resolve_real_git || true)"
if [[ -z "$REAL_GIT" ]]; then
  block "unable to resolve underlying git binary (set AGENT_GIT_REAL_BIN)" "$*"
fi

ORIG_ARGS=("$@")
TARGET_DIR="$PWD"
SUBCMD=""
SUBARGS=()

# 1. Parse leading global git options before the subcommand
i=0
while [[ $i -lt $# ]]; do
  arg="${ORIG_ARGS[$i]}"
  case "$arg" in
    -C)
      ((++i))
      [[ $i -lt $# ]] || block "missing argument for -C" "${ORIG_ARGS[@]+"${ORIG_ARGS[@]}"}"
      TARGET_DIR="${ORIG_ARGS[$i]}"
      ;;
    -C*)
      TARGET_DIR="${arg#-C}"
      ;;
    -c|-c*|--config-env*|--git-dir*|--work-tree*|--exec-path*|--namespace*|--bare)
      block "global option '$arg' is forbidden for agents" "${ORIG_ARGS[@]+"${ORIG_ARGS[@]}"}"
      ;;
    -p|--paginate|-P|--no-pager|--version)
      ;;
    -*)
      block "unrecognized global option '$arg'" "${ORIG_ARGS[@]+"${ORIG_ARGS[@]}"}"
      ;;
    *)
      SUBCMD="$arg"
      SUBARGS=("${ORIG_ARGS[@]:$((i+1))}")
      break
      ;;
  esac
  ((++i))
done

# Allow bare `git --version` or no-subcommand invocation
if [[ -z "$SUBCMD" ]]; then
  exec "$REAL_GIT" "${ORIG_ARGS[@]+"${ORIG_ARGS[@]}"}"
fi

# 2. Strict subcommand allowlist (blocks prune, gc, reflog, reset, clean, rebase, merge, worktree, config, tag, stash, filter-repo)
case "$SUBCMD" in
  status|diff|log|show|add|commit|fetch|push|rev-parse|branch|switch|checkout|mv|rm|grep|ls-files|blame|merge-base|rev-list|symbolic-ref|shortlog|describe)
    ;;
  *)
    block "subcommand '$SUBCMD' is not in worker agent allowlist" "${ORIG_ARGS[@]+"${ORIG_ARGS[@]}"}"
    ;;
esac

# 3. Global flag ban across all allowed subcommands
for a in "${SUBARGS[@]+"${SUBARGS[@]}"}"; do
  case "$a" in
    --no-verify)
      block "--no-verify hook bypass is forbidden" "${ORIG_ARGS[@]+"${ORIG_ARGS[@]}"}"
      ;;
  esac
done

current_branch="$("$REAL_GIT" -C "$TARGET_DIR" symbolic-ref --short HEAD 2>/dev/null || true)"

# 4. Per-subcommand guardrails
case "$SUBCMD" in
  commit)
    if [[ -z "$current_branch" || "$current_branch" == "master" || "$current_branch" == "main" ]]; then
      block "direct commits to '${current_branch:-detached}' are forbidden; use an agent/* worktree branch" "${ORIG_ARGS[@]+"${ORIG_ARGS[@]}"}"
    fi
    for a in "${SUBARGS[@]+"${SUBARGS[@]}"}"; do
      case "$a" in
        -n|--amend)
          block "flag '$a' is forbidden on agent commits" "${ORIG_ARGS[@]+"${ORIG_ARGS[@]}"}"
          ;;
      esac
    done
    ;;

  push)
    if [[ ! "$current_branch" =~ ^agent/ ]]; then
      block "agents may only push from 'agent/*' branches (current: '${current_branch:-detached}')" "${ORIG_ARGS[@]+"${ORIG_ARGS[@]}"}"
    fi
    for a in "${SUBARGS[@]+"${SUBARGS[@]}"}"; do
      case "$a" in
        -f|--force|--force-with-lease*|--force-if-includes|--mirror|--delete|-d|--all|--tags|--prune|-n)
          block "destructive push flag '$a' is forbidden" "${ORIG_ARGS[@]+"${ORIG_ARGS[@]}"}"
          ;;
        +*|:*)
          block "refspec force/delete syntax '$a' is forbidden" "${ORIG_ARGS[@]+"${ORIG_ARGS[@]}"}"
          ;;
        master|main|refs/heads/master|refs/heads/main|*:master|*:main|*:refs/heads/master|*:refs/heads/main)
          block "pushing to trunk ref '$a' is forbidden" "${ORIG_ARGS[@]+"${ORIG_ARGS[@]}"}"
          ;;
      esac
    done
    ;;

  branch)
    for a in "${SUBARGS[@]+"${SUBARGS[@]}"}"; do
      case "$a" in
        -d|-D|--delete|-m|-M|--move|-c|-C|--copy|-f|--force|--set-upstream-to*|--unset-upstream)
          block "branch mutation flag '$a' is forbidden for agents" "${ORIG_ARGS[@]+"${ORIG_ARGS[@]}"}"
          ;;
      esac
    done
    ;;

  checkout|switch)
    for a in "${SUBARGS[@]+"${SUBARGS[@]}"}"; do
      case "$a" in
        -f|--force|--discard-changes|--orphan|master|main|.)
          block "checkout/switch target or flag '$a' is forbidden" "${ORIG_ARGS[@]+"${ORIG_ARGS[@]}"}"
          ;;
      esac
    done
    ;;

  fetch)
    for a in "${SUBARGS[@]+"${SUBARGS[@]}"}"; do
      case "$a" in
        -p|--prune|-P|--prune-tags|-f|--force)
          block "fetch flag '$a' is forbidden for agents" "${ORIG_ARGS[@]+"${ORIG_ARGS[@]}"}"
          ;;
      esac
    done
    ;;

  rm)
    for a in "${SUBARGS[@]+"${SUBARGS[@]}"}"; do
      case "$a" in
        -f|--force)
          block "git rm -f is forbidden for agents" "${ORIG_ARGS[@]+"${ORIG_ARGS[@]}"}"
          ;;
      esac
    done
    ;;
esac

exec "$REAL_GIT" "${ORIG_ARGS[@]+"${ORIG_ARGS[@]}"}"
