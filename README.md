# engineering-standards

My engineering conventions, in one place, in a form a repo can actually consume.

Global agent conventions already distribute through symlinked skill directories. Per-repo
files — `.editorconfig`, `AGENTS.md`, `docs/adr/` — cannot be linked that way, so in practice
they get copied once and then quietly rot. This repo fixes that half: `standards/` is vendored
into each consuming repo and a scheduled workflow opens a **pull request** whenever the vendored
copy falls behind upstream.

Drift you can see in a PR is a decision. Drift you cannot see is just entropy.

> **Status: released at `v0.17.0`.** Every file described below exists. The sync script is tested
> end-to-end against a fixture upstream — added, changed and deleted files, idempotent re-run,
> `-WhatIf`, and a verified refusal to write outside `standards/` — but has not yet run against a
> live consuming repository, and no repository has consumed the standards set yet.

---

## What is here

| Path | Synced downstream? | Purpose |
|---|---|---|
| `standards/` | **Yes** — the synced set | The conventions themselves. Read-only in consuming repos. |
| `standards/skills/` | **Yes** — inside `standards/` | Agent-skill projection. The numbered file stays the rule. |
| `templates/` | No — seeded once | Starting points a repo edits and owns: `AGENTS.md`, ADR scaffolding, domain-doc template, PR template. Optional AI-tooling notes under `templates/docs/ai/` (APM, agentrc, AGT, Perseus/Vault) — suggestions, not conventions. |
| `branch-location-guard/` | No — copied per repo | Fail-closed `.githooks/` enforcing Branching location (`BRANCH_GUARD_BASE`); see its `ROLLOUT.md`. |
| `git-governance/` | No — installed per host | Drop-in Bash and PowerShell governance scripts enforcing Standard 19 (`agent-git-guard.sh`, `agent-worktree.sh`, `integrator-gate.sh`, `gh-protect-master.sh`, convergence audits). |
| `pii-guard/` | No — copied per repo | Reusable PII/secret gate kit (`scripts/content-guard.py`, `.githooks/pre-push`, CI PII/Gitleaks gate, `keep-private.yml`, `sync-public-to-private.yml`, `.gitignore` snippet) enforcing Standard 19.7; excludes `.content-guard-patterns.json`. |
| `scripts/` | No | `Sync-Standards.ps1` · `Test-NoProprietaryLeak.ps1` · `Test-StandardsIntegrity.ps1` · `Link-StandardsSkills.ps1` |
| `.github/workflows/` | `standards-sync.yml` only (downstream) | Sync opens the drift PR downstream; verify and release-on-version-bump run here (release is upstream-only). |

### The standards set

| File | Owns |
|---|---|
| `00-response-and-collaboration.md` | How an assistant should answer; **Conventions first** before any other work |
| `01-architecture-defaults.md` | Multi-tenancy, read/write separation, result types, idempotency for money, contention |
| `02-database-standards.md` | The database **rules** — exact types, tenant predicate, isolation, SARGability, indexing, scale, migrations |
| `03-engineering-hygiene.md` | Style by configuration, git (no stray branches; stacked PR order), secrets, compliance, tests, dependencies |
| `04-documentation-layout.md` | Where docs live and which file owns what, and **planning item identifiers** |
| `05-decision-records.md` | ADR format; required by cost to reverse, not by importance |
| `06-review-standards.md` | The two review axes, kept deliberately unmerged |
| `07-repo-layout.md` | Directory shape, naming, and the conventions/context division |
| `08-keeping-documents-current.md` | What closing something obliges: the surfaces to sync, the stale-reference sweep, the debt marker |
| `09-durable-references.md` | What may be written down: never an absolute path, never a volatile number |
| `10-repository-and-worktree-layout.md` | `root` + sibling worktrees, `fully-merged`, never work on the base; **No stray branches** (10.10) |
| `11-evidence-and-verification.md` | What counts as proof: the right harness, rename before absence, a bind is not reachability |
| `12-data-handling-and-boundaries.md` | Open databases, interoperability boundaries, line-ending policy, and where secrets may not go |
| `13-concurrent-agents-and-working-memory.md` | Single writer per file, whole-file writes, and why a snapshot is not working memory |
| `14-agent-working-directories-and-file-placement.md` | Where an agent puts things: links into `agents/`, keepables in a worktree, scratch in `.temp/` |
| `15-workflow-and-plan-pair.md` | Recurring work produces a workflow **and** a plan, and the workflow never references the plan |
| `16-working-memory-protocol.md` | Three working-memory surfaces and the ordered rule that picks one; a snapshot is not working memory; file handover when the team's board is unreachable |
| `17-agent-execution.md` | Rules live in files the work is checked against; script-first; completion by notice; detached work survives a disconnect |
| `18-deploy-artifacts-are-not-source.md` | Published runtime trees are release snapshots, not editable repos; publish-only path from `fully-merged` |
| `19-git-strategy-and-agent-guardrails.md` | Loss-proof Git strategy, worker allowlist guard, global safety defaults, isolated sibling worktrees, serialized integrator gate, and convergence playbook |
| `20-single-route-quota-pool-on-a2a.md` | One A2A route per quota pool; open multi-provider harnesses must not second-path a subscription that already has a dedicated harness or CLI peer |

### The scripts

| Script | Does |
|---|---|
| `Sync-Standards.ps1` | Mirrors `standards/` from upstream, deletions included. Verifies its target resolves inside the repository root and **refuses to run otherwise**. Never commits, pushes or merges — it changes files and reports; the workflow decides what to do with that. |
| `Test-NoProprietaryLeak.ps1` | Fails on a denied name, a credential pattern, a machine-local path, or a committed `*.private.md`. |
| `Test-StandardsIntegrity.ps1` | Vendoring header on every standard, valid semver, resolvable relative links, ADR index consistency. |

---

## Agent skills

[`standards/skills/`](standards/skills/README.md) is the same conventions in the form a harness
loads on demand. One skill per standards file, plus the router
[`apply-engineering-standards`](standards/skills/apply-engineering-standards/SKILL.md).
The harness indexes each description. On a match it loads that skill, and the skill's first
step is to read the numbered file. If they disagree, the numbered file wins.

Link the directories into the harness. Do not copy them.

## Using it

**New repo** — generate from this template on GitHub, then delete what you do not need.
`templates/` is yours to edit from that moment; `standards/` is not.

**Existing repo** — copy `standards/` in and commit, then add
`.github/workflows/standards-sync.yml` too and the next scheduled run keeps it current. Without
that workflow, re-copy by hand when `standards/VERSION` changes.

Either way `standards/` is **read-only downstream**. Every file under it says so in its own
header, because a rule stated only in a README is a rule nobody reads. Disagree with a
standard? Change it here, upstream, and let the PR carry it everywhere.

### How the sync behaves

*The workflow exists and runs on its weekly cron. It has not yet run against a consuming
repository — every run so far has been in this repository, where there is nothing to sync.*

Weekly cron plus `workflow_dispatch`. It fetches this repo, diffs `standards/**` against the
local copy, and opens or updates a PR titled `Standards sync: <from> → <to>` using
`standards/VERSION`.

It **never auto-merges** and **never touches anything outside `standards/`**.

---

## The rule that governs every line here

**The template carries the convention, never the instance.**

If a line names a repo, org, client or product, it is project context and belongs in that
project's own `AGENTS.md` — not here. This repo is public precisely because conventions are
method, not material; the moment an instance leaks in, that stops being true.

This is enforced, not promised. `scripts/Test-NoProprietaryLeak.ps1` runs on every push and
fails the build on a denied name, a credential pattern, a machine-local path, or a committed
`*.private.md`. It stores its deny list as SHA-256 digests so that the guard does not itself
publish the names it exists to exclude.

---

## Composition — which document owns what

Three documents cover overlapping database ground. There is no third copy of the same content:

| Document | Owns | Shape |
|---|---|---|
| `standards/02-database-standards.md` | **The rule** — what must be true | "Money is `decimal`. Every query carries a tenant predicate." |
| `standards/reference/dotnet-sql-baseline.md` | **The review checklist** — how to spot a breach in a diff | "Lost update: a `SaveChanges` on an entity fetched earlier in the same method." |
| `AI-CONTEXT.md` §5 *(public CV repo)* | **The public summary** | Prose, for a reader not in the codebase |

Where `02` and the public summary disagree, **`02` wins** and the summary is updated to match.

---

## Licence

MIT — see [`LICENSE`](./LICENSE).
