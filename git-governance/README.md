# Git Governance Tooling

Drop-in scripts enforcing **Standard 19 ([`standards/19-git-strategy-and-agent-guardrails.md`](../standards/19-git-strategy-and-agent-guardrails.md))** across agent execution hosts, developer workstations, and remote repositories. These scripts complement [`branch-location-guard/`](../branch-location-guard/ROLLOUT.md) (which owns repository-local Git hooks and remote branch-creation policy tests).

## Contents

| File | Environment | Purpose |
| :--- | :--- | :--- |
| `scripts/git-converge-audit.sh` | POSIX / Agent host | Read-only-by-default multi-repo audit, global safety config installer, verified `--all` `.bundle` backups, and safe `-d` merged branch cleanup |
| `scripts/Invoke-GitConvergeAudit.ps1` | Windows Workstation (PowerShell) | Windows equivalent with native `-WhatIf` support |
| `scripts/git-legacy-converge.sh` | POSIX / Agent host | Dry-run-by-default one-time legacy convergence helper (`audit`, `rescue`, `archive-wip`, `prune-merged`) |
| `scripts/Invoke-GitLegacyConverge.ps1` | Windows Workstation (PowerShell) | Windows PowerShell companion for legacy convergence (`Audit`, `Rescue`, `ArchiveWip`, `PruneMerged`) |
| `scripts/agent-git-guard.sh` | Agent runner `PATH` | Hardened allowlist `git` wrapper blocking destructive commands, hook bypasses, `-c` config injection, and direct trunk mutations |
| `scripts/agent-worktree.sh` | Orchestrator | `flock`-serialized `spawn`, `list`, `teardown`, and `archive-teardown` for isolated `agent/{role}/{task-id}` sibling worktrees |
| `scripts/integrator-gate.sh` | Integrator | Single-authority `flock`-serialized rebase, build/test verification, and PR squash-merge (`--mode pr`) or FF push (`--mode direct`) |
| `scripts/gh-protect-master.sh` | Cloud / GitHub CLI | Dry-run-by-default rollout of branch protection and merge settings across active repositories |

## Installation

Set `INSTALL_BIN` (for orchestrator/operator tools) and `AGENT_GIT_GUARD_DIR` (for the worker `git` shim) to your host's installation directories:

```bash
# 1. Install orchestrator and operator scripts
install -d "${INSTALL_BIN}"
install -m 755 git-governance/scripts/agent-worktree.sh "${INSTALL_BIN}/agent-worktree.sh"
install -m 755 git-governance/scripts/integrator-gate.sh "${INSTALL_BIN}/integrator-gate.sh"
install -m 755 git-governance/scripts/git-converge-audit.sh "${INSTALL_BIN}/git-converge-audit.sh"
install -m 755 git-governance/scripts/gh-protect-master.sh "${INSTALL_BIN}/gh-protect-master.sh"

# 2. Install worker agent PATH wrapper (isolate from interactive operator PATH)
install -d "${AGENT_GIT_GUARD_DIR}"
install -m 755 git-governance/scripts/agent-git-guard.sh "${AGENT_GIT_GUARD_DIR}/git"
```

Inject the wrapper into agent runner or tool-boundary environments only:

```bash
export PATH="${AGENT_GIT_GUARD_DIR}:${PATH}"
export AGENT_ROLE="worker"
```

## Mode alignment (`integrator-gate.sh` + `gh-protect-master.sh`)

* **Default (`--mode pr`):** `integrator-gate.sh` pushes the verified rebased `agent/*` branch and squash-merges via `gh pr merge`. Match with `gh-protect-master.sh --apply` (PRs required, linear history enforced).
* **Direct FF (`--mode direct`):** `integrator-gate.sh` pushes fast-forward directly to `origin/<trunk>` with `--force-with-lease`. Match with `gh-protect-master.sh --allow-direct-ff --apply`.

## Verification checklist

1. **Syntax check all Bash scripts:**
   ```bash
   find git-governance/scripts -name '*.sh' -exec bash -n {} +
   ```
2. **Test the agent PATH wrapper (expect exit 0 for `status`, exit 126 for blocked commands):**
   ```bash
   PATH="${AGENT_GIT_GUARD_DIR}:$PATH" git status
   PATH="${AGENT_GIT_GUARD_DIR}:$PATH" git -C . status
   PATH="${AGENT_GIT_GUARD_DIR}:$PATH" git prune
   PATH="${AGENT_GIT_GUARD_DIR}:$PATH" git -c core.hooksPath=/dev/null commit --allow-empty -m "test"
   PATH="${AGENT_GIT_GUARD_DIR}:$PATH" git push --force origin main
   ```
3. **Dry-run GitHub protection before applying:**
   ```bash
   "${INSTALL_BIN}/gh-protect-master.sh"
   "${INSTALL_BIN}/gh-protect-master.sh" --only "my-test-repo" --apply
   ```
4. **End-to-end worktree + integrator smoke test on a scratch repo (`<repo>/root` layout):**
   ```bash
   agent-worktree.sh spawn "${REPOS_ROOT}/scratch/root" worker task-101
   # (commit work inside spawned sibling worktree and push agent/worker/task-101)
   integrator-gate.sh --repo "${REPOS_ROOT}/scratch/root" --branch agent/worker/task-101 --verify-cmd "true" --mode pr
   agent-worktree.sh teardown "${REPOS_ROOT}/scratch/root" "${REPOS_ROOT}/scratch/worker-task-101" --pr <PR_NUMBER>
   ```
