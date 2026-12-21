<!-- ─────────────────────────────────────────────────────────────────────────────
     VENDORED — READ-ONLY IN THIS REPOSITORY.
     This file is synced from the upstream engineering-standards repository.
     Local edits are overwritten by the next standards-sync pull request.
     Disagree with a rule? Change it upstream and let the sync carry it everywhere.
     ───────────────────────────────────────────────────────────────────────────── -->

# 19 — Git strategy and parallel agent guardrails

- **Status:** Active
- **Applies to:** Cloud remotes, agent execution hosts, and developer workstations
- **Companion tooling:** [`git-governance/`](../git-governance/README.md) and [`branch-location-guard/`](../branch-location-guard/ROLLOUT.md)

---

## 19.1 Purpose

Define a single, loss-proof Git operating model across cloud remotes, parallel agent execution
hosts, and developer workstations so concurrent AI agents and human engineers can work without
corrupting working trees, losing unreachable commits, or causing trunk divergence.

**Rule.** Cloud (`origin/<default>`, where `<default>` is the remote default branch — `main` or
`master`) is the sole canonical trunk and release authority. An agent execution host is an
ephemeral, worktree-isolated execution plane where parallel agents never share a working
directory and never push directly to trunk.

This standard governs code repositories using the [`10-repository-and-worktree-layout.md`](./10-repository-and-worktree-layout.md)
`root/` + sibling worktree layout. Dedicated single-branch documentation or root hubs with no
runnable surface remain governed by their repository-local hooks.

---

## 19.2 Git strategy by environment

| Layer | Role | Branching and merge model | Isolation and sync rule |
| :--- | :--- | :--- | :--- |
| **Cloud (Remote)** | Canonical source of truth and release gate | Protected `<default>`; **squash-and-merge** (or serialized merge queue) for PRs so trunk history remains linear and cleanly revertible | No direct pushes, no force pushes, no branch deletion on trunk; cloud agents open PRs only |
| **Agent execution host** | High-concurrency agent execution plane | Trunk-based with short-lived branches `agent/{role}/{task-id}` branched from `origin/<default>`; **single serialized integrator** merges verified work | **One `git worktree` per agent task** as a sibling of `root/` (`<repo>/<worktree-name>`); never run two agents in the same checkout directory |
| **Workstation** | Architecture, reviews, conflict resolution | Feature branches `dev/{topic}` or direct PR review; fast-forward local trunk from Cloud only (`git pull --ff-only`) | Treat local `root/` as a read-only mirror of `origin/<default>`; never commit directly in `root/` |

### 19.2.1 Why parallel agents require sibling worktrees and a single integrator

1. **No shared index or working tree.** Parallel agents running in the same directory race on
   `.git/index.lock`, stage each other's edits, and corrupt branch state. Spawn one isolated
   sibling worktree per task (`agent-worktree.sh spawn <repo-root-checkout> <role> <task-id>`)
   and tear it down only after the commit SHA is reachable from `origin/<default>`, anchored by an
   `archive/*` tag, or matched to a merged PR `headRefOid`.
2. **Decouple authoring from integration.** Worker agents commit only to their assigned
   `agent/{role}/{task-id}` branch and push that ref. Integration flows through one
   `flock`-serialized authority (`integrator-gate.sh`) that rebases onto latest
   `origin/<default>`, executes the verification command, and merges one branch at a time.
3. **Cloud wins every sync.** Before spawning a worktree, always run `git fetch origin` and branch
   from `origin/<default>` — never from a potentially stale local branch.

---

## 19.3 Command governance for agents

Worker agent environments enforce an **allowlist** via `git-governance/scripts/agent-git-guard.sh`
(installed at `${AGENT_GIT_GUARD_DIR}/git` and prepended to `PATH` inside agent runners and
tool boundaries), backed by `branch-location-guard/` Git hooks and remote branch protection.

**Worker agent allowlist:** `status`, `diff`, `log`, `show`, `add`, `commit` (on `agent/*` only;
no `--amend`, `-n`, or `--no-verify`), `fetch` (without `--prune` or `--force`), `push` (to
`agent/*` only; no force, delete, or trunk targets), `rev-parse`, `branch` (read-only),
`switch`/`checkout` (non-destructive; never trunk), `mv`, `rm` (without `-f`), `grep`, `ls-files`,
`blame`, `merge-base`, `rev-list`, `symbolic-ref`, `shortlog`, `describe`.

### 19.3.1 Hard block for all agents (zero exceptions)

| Category | Blocked commands and flags | Failure mode in parallel setups |
| :--- | :--- | :--- |
| **Object-store destruction** | `git prune`, `git gc --prune=now`, `git gc --aggressive`, `git reflog expire`, `git reflog delete` | Permanently erases unreachable commits and dangling blobs before recovery is possible |
| **History and remote rewriting** | `git push --force`, `git push -f`, `git push --mirror`, `git push --delete <trunk>`, `git push origin :<trunk>`, `git filter-repo`, `git filter-branch` | Overwrites another agent's or engineer's pushed commits on shared refs |
| **Working-tree obliteration** | `git reset --hard`, `git clean -f` / `-fd` / `-fdx`, `git checkout -- .`, `git restore --worktree --staged .` | Destroys untracked files and uncommitted work with no reflog entry |
| **Forced ref deletion** | `git branch -D`, `git tag -d`, `git update-ref -d` | Drops unmerged branches or immutable archive tags silently |
| **Direct trunk mutation** | `git checkout <trunk>` / `git switch <trunk>` followed by `commit`, `merge`, or `push origin <trunk>` | Causes divergent local trunk states between execution hosts and Cloud |
| **Guardrail bypasses** | `--no-verify`, `-n`, `-c` config injection, `--git-dir`, `--work-tree`, `git config` writes, `rm -rf .git` | Disables pre-commit/pre-push hooks or alters hook paths and remotes |

### 19.3.2 Orchestrator-only commands (human or integration gate only)

* `git merge`, `git rebase`, `git cherry-pick` targeting trunk.
* `git worktree remove` (permitted only without `--force`, after verifying the tip SHA is reachable
  from `origin/<default>`, an `archive/*` tag, or a merged PR matching `headRefOid`).
* `git push --force-with-lease` (strictly scoped to an agent's own `agent/{role}/{task-id}`
  branch during integrator rebase, never trunk).

---

## 19.4 Mandatory global Git safety configuration

Apply on every agent execution host and developer workstation before running convergence or
parallel agent workloads:

```bash
git config --global gc.pruneExpire 90.days.ago
git config --global gc.reflogExpire 180.days.ago
git config --global gc.reflogExpireUnreachable 90.days.ago
git config --global pull.ff only
git config --global fetch.prune false
git config --global core.autocrlf input
```

**Line endings rule.** Keep `core.autocrlf input` globally (including on Windows) and rely on
repository `.gitattributes` rules (`*.sh text eol=lf`, `*.ps1 text eol=crlf`) so shell scripts are
never checked in with CRLF line endings.

---

## 19.5 Safe repository convergence playbook

Execute this sequence in strict order when converging open branches and cleaning up repositories
before new work:

> **Critical distinction:** `git fetch origin --prune` is **safe** (it removes only stale local
> remote-tracking pointers). `git prune` is **destructive** (it deletes unreachable loose objects
> from `.git/objects`) and is strictly prohibited during convergence.

1. **Apply safety defaults and create verified offline bundles.** Run
   `git-converge-audit.sh --apply-safe-config --create-bundles` on POSIX hosts or
   `Invoke-GitConvergeAudit.ps1 -ApplySafeConfig -CreateBundles` on Windows. Confirm every
   repository prints `[BACKUP OK]` (`git bundle verify` passes).
2. **Inventory trunk and all unmerged refs.** Check `origin/HEAD` for `<default>`, fast-forward
   only from `origin/<default>`, and list `git branch -a --no-merged origin/<default>`.
3. **Review before merging.** Inspect commit logs (`git log --oneline origin/<default>..REF`) and
   diff stats (`git diff --stat origin/<default>...REF`) for every unmerged branch. Classify each
   branch before touching trunk:
   * **Merge:** Active work with clean deltas not yet on trunk.
   * **Selective reconcile:** Conflicting or partially overlapping branches — merge with
     `--no-ff --no-commit`, inspect staged diffs, drop stray backup artifacts, and commit cleanly.
   * **Archive only:** Superseded WIP or dirty snapshot branches — preserve via
     `git tag archive/<name>-<YYYYMMDD> <ref>` and `git push origin --tags` instead of merging
     stale state.
4. **Integrate in dependency order and verify.** Run syntax checks (`bash -n`), repository tests
   (`branch-location-guard/Run-Tests.ps1`, `branch-location-guard/tests/test-posix-path.sh`), and
   `git diff --check`.
5. **Push trunk and archive tags, then apply the mandatory post-merge cleanup in §19.6.**
6. **Lock down Cloud trunk protection.** Run `gh-protect-master.sh` in dry-run mode first, resolve
   any default-branch drift, then run with `--apply` aligned to your integrator mode (`--mode pr`
   default, or `--allow-direct-ff` for `--mode direct`).

---

## 19.6 Integration with existing repository standards

* **`branch-location-guard/` and [`10-repository-and-worktree-layout.md`](./10-repository-and-worktree-layout.md):**
  Continue using `branch-location-guard/` for repository-local Git hooks (`pre-commit`, `pre-push`,
  `post-checkout`, `reference-transaction`) and branch-creation policy checks. The
  `git-governance/` scripts enforce the companion workstation, runner `PATH`, worktree orchestrator,
  and remote branch protection layers.
* **[`03-engineering-hygiene.md`](./03-engineering-hygiene.md):** `git-governance/` reinforces
  stacked PR merge ordering, safe deletion, and zero force-pushes to trunk.
* **Agent onboarding:** Reference this standard in `AGENTS.md` and point worker runner `PATH`
  configuration at `${AGENT_GIT_GUARD_DIR}/git`.

## 19.6 Mandatory local branch cleanup after merge

The integrator owns local cleanup as part of completing each merge. After fetching the target
remote, verify that the PR merged and that the local source branch tip is preserved. For squash
or rebase merges, compare the exact local tip with the merged PR's `headRefOid` and retain a
verified archive ref when the original commits are not reachable from a retained remote branch.

Remove the clean linked worktree using the safeguards in §19.3.2, including checking for
untracked and ignored files. Then remove the local branch with `git branch -d`. Verify that both
the worktree registration and local branch ref are gone. Apply this to every local task branch
whose work merged. Keep the remote default and the repository's designated `fully-merged`
branch where it exists.

If the worktree contains local files, the tip has additional unmerged commits, or safe deletion
is refused, preserve it. Record the exact blocker and owner before closing the merge task.
Clean stale remote-tracking refs with `git fetch origin --prune`.
