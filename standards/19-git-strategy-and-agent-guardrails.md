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
5. **Push trunk and archive tags, then safely prune merged refs.** Delete only fully merged local
   branches with `git branch -d` (never `-D`), then clean stale remote-tracking pointers with
   `git fetch origin --prune`.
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

---

## 19.7 Open-source upstreams and private downstreams

**Rule.** An open-source component maintained downstream has a `public-<component>`
repository and a separate `private-<component>` repository. The public repository is a native
fork of the canonical open-source upstream where the hosting provider supports it; the
private repository is an independent, access-controlled mirror sharing the approved public
baseline and is never a member of a public fork network. For an original public project, the
public repository is the canonical public baseline rather than a fork.

Record upstream identity, licensing, both repository roles, default branches and deployed pin
in the owning repository's context. Inventory unmodified infrastructure dependencies and
pinned upstream images separately from downstream-maintained source; record their sources,
licenses, versions and deployment pins. Include a public/private pair for each upstream the
owner designates for management, including a pinned dependency if the owner designates it.
Do not silently exclude a requested component or create speculative pairs for merely
transitive packages. Verify applicable license, attribution, redistribution and network-use
obligations before copying, modifying, deploying or contributing code.

### 19.7.1 Development and inward synchronization

All environment-specific work and runtime builds originate in the private repository from a
reviewed integrated revision under [standard 10](./10-repository-and-worktree-layout.md) and
[standard 18](./18-deploy-artifacts-are-not-source.md). The public repository may run validation
builds but is never the private environment's release or deployment authority. Synchronize
canonical upstream to the public default branch, then to private integration through reviewed
pull requests, retaining private changes. Private worktree upstream references are fetch-only;
ordinary developer pushes target the private origin.

Repository creation or migration starts with a verified inventory of refs, provenance,
downstream consumers, builds and recoverable backups. Never rename, discard, overwrite, expose
or change the visibility of a private repository as a synchronization shortcut.

### 19.7.2 Outward promotion: private draft first

A public branch and a public draft pull request are already public disclosure. Never push an
operational private branch, private-only Git ancestry, private tag, artifact, unfiltered patch
or private metadata to the public remote. Prepare an isolated promotion checkout in the
private repository from a verified public baseline, selecting only changes proposed for
release. Inspect the dependency closure and apply a sanitized patch or cherry-pick, constructing
clean commits, author identities and messages where necessary. Preserve required upstream
copyright and attribution. The prospective public commits descend only from the approved
public baseline, never from operational private history.

Open the promotion request as a **private draft pull request**. It holds the candidate
revision, public destination and base SHA, prospective public patch and metadata digest,
scanner versions and results, and the owner's subsequent approval evidence. Keep private
provenance, private review context and rejection details on the private side only. Once the
trusted scans pass, the designated owner explicitly approves the exact candidate SHA or
ordered commit range, prospective base SHA, content and metadata digest, and destination while
the request is still private. A changed revision, base, patch, metadata or destination
invalidates that approval and requires fresh scans and review.

No outward write, including a public draft branch or pull request, occurs until the exact
prospective disclosure has passed the gate and has explicit owner approval. The gate may
then publish only that approved clean branch and create a public draft pull request; it
never automatically merges it or submits an upstream contribution.

### 19.7.3 Fail-closed publication gate

Use trusted policy and scanner revisions independent of the candidate. Scan the prospective
full public tree; every newly reachable commit, including history-only and deleted content;
filenames; commit author and committer identities and messages; pull request title and body;
documentation; generated artifacts; and material referenced by binary or large-file pointers.
The gate detects personal information, credentials, private identifiers, hostnames, paths,
operational and customer data, and environment-specific configuration. General detectors and
a private exact-pattern set are both required for outward promotion. Keep exact patterns
outside public history. Missing or failed checks, required pattern configuration, or
unscannable material block publication.

Private-only path exclusions are taken from trusted policy on the approved base, changed
only in a separately reviewed policy change, and enforced as absences in the prospective
public tree. A candidate may not change the policy that assesses its own promotion. Do not
print matching values, sensitive paths or unredacted diagnostics in public logs.

Test redaction, missing-pattern failure, metadata, history-only leakage and private-path
exclusion. Run the gate entirely on the private side before any public upload and make
least-privilege public write credentials available only to the approved promoter. Re-scan
the exact public pull request head before marking it ready or merging; enforce the passing
scan and approval with branch protection, stale-approval dismissal and review of the
latest pushed revision. A draft-reversion gate is supplemental, not a substitute for
pre-publication approval. No outward sweep, mirror push or promotion is triggered merely by
opening or synchronizing a private pull request. No bypass when a gate is unavailable,
failed or inconclusive.

### 19.7.4 Integration and verification

Inward synchronization and outward promotion use independent pull requests, a single serialized
integrator and explicit ref checks. A sanitized public contribution is submitted to the
canonical upstream only after the public pull request passes its checks and the owner
separately authorizes the upstream submission. Verify repository visibility, ancestry,
synchronization direction, scan evidence, test results and deployed pin; report any
unverified safeguard.
