# Changelog

Notable changes to this repository. Changes under `standards/` are what downstream repos
actually receive, so they are listed first in each release and carry the `standards/VERSION`
they ship with.

Format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versioning is
[Semantic Versioning](https://semver.org/spec/v2.0.0.html) applied to the standards set:

- **Major** — a rule is removed or reversed; downstream repos may now be non-compliant.
- **Minor** — a rule is added, or an existing one materially tightened.
- **Patch** — wording, links, typos; no change to what is required.

## [Unreleased]

### Added — `standards/` (`standards/VERSION` `0.20.0` → `0.21.0`)

- **Standard `18.7` (`standards/18-deploy-artifacts-are-not-source.md`):** storage tiers
  stated by drive type, never by drive letter — logs on rotational media only (never on
  any solid-state drive), only hot-path service bundles on the primary solid-state
  volume, harnesses and interactive files on their own tier; configured
  deploy/runtime/log roots resolve each tier at use time. Recorded in
  [`docs/adr/0003-storage-tiers-by-drive-type.md`](docs/adr/0003-storage-tiers-by-drive-type.md).
  This supersedes the prior guidance placing data/logs under the service tree.
  Review checklist moves to `18.8` with a storage-tier row.
- **`docs/adr/0003-storage-tiers-by-drive-type.md`:** new Architecture Decision Record
  (Accepted, Costly, 2026-12-05) with Context, Options considered (including do-nothing),
  Decision, and Consequences; indexed in `docs/adr/README.md` in the same change.
- **`standards/skills/deploy-artifacts/SKILL.md`:** step 7 applies the storage-tier rule
  and the done-when gate points at the renumbered checklist (`18.8`).

### Added — repository (not vendored; `standards/VERSION` unchanged)

- **`.github/workflows/release-on-version-bump.yml`:** on every `standards/VERSION`
  increase that reaches the default branch, publish an annotated `v<VERSION>` tag and
  a GitHub Release whose notes are the matching `CHANGELOG.md` block. Runs only on
  the default branch and only in this upstream kit (or when Actions variable
  `PUBLISH_STANDARDS_RELEASES=true` is set), so template clones stay inert. Never
  moves an existing tag or release; marks pre-release versions with GitHub's
  prerelease flag; manual `workflow_dispatch` can backfill a missing Release for an
  existing tag and supports a dry run.

## [0.25.0] — 2026-12-29

### Added — `standards/` (`standards/VERSION` `0.24.0` → `0.25.0`)

- **Standard `00` (`standards/00-response-and-collaboration.md`) & `response-and-collaboration` skill:**
  require a plain-language one-liner with no acronyms instead of raw error codes; scope
  the manager-only delegation rule to Grok bots only (all other agents perform their
  assigned work and may use advisor/A2A skills when sensible).
- **Standard `07` (`standards/07-repo-layout.md`):** codified the **hub-and-spoke
  (pointer) pattern** for `AGENTS.md` — concise routing hub (target <= 200 lines),
  standards & documentation pointer index, multi-tool pointer wiring (`CLAUDE.md`
  `@AGENTS.md`, `.github/copilot-instructions.md`, `.cursor/rules/*.mdc`), scoped
  subfolder `AGENTS.md` overrides, glob-triggered rules, golden-file pointers, and
  Git-as-SOT for public standards (MCP `standards_get` + raw GitHub fallback; object
  storage for private/large estate docs only).
- **`standards/skills/repo-layout/SKILL.md`:** aligned step 4 with the hub-and-spoke
  `AGENTS.md` pattern, Git-SOT rule, and multi-tool/golden-file pointers.

### Added — repository (not vendored; `standards/VERSION` unchanged)

- **`.github/workflows/pages.yml`:** publish `standards/` and `README.md` to GitHub
  Pages on push to `main` (and `workflow_dispatch`) for human browsing.

### Changed — `templates/` (seeded once; not vendored)

- **`templates/AGENTS.md.template`:** refactored into a hub-and-spoke template with a
  complete **Standards & Documentation Pointer Index** (`00`–`20` + SQL review baseline),
  working agreement & guardrails, permissions & safety boundaries, golden-file pointers,
  multi-tool wiring note, and definition of done.

## [0.24.0] — 2026-12-20

### Changed — `standards/` (`standards/VERSION` `0.23.0` → `0.24.0`)

- **Standard `10.9` (`standards/10-repository-and-worktree-layout.md`):** the mandatory safe
  prune-and-sync now has two explicit lifecycle points — before creating a worktree and
  immediately after opening a pull request. Safe pruning is limited to stale remote-tracking
  references; local branches and worktrees are never deleted as part of it, and divergence is
  reported rather than forced.
- **Standard `10.11` and `standards/skills/repository-worktrees/SKILL.md`:** align the review
  checklist and agent order of work with the post-pull-request safe sync.

## [0.23.0] — 2026-12-20

### Changed — `standards/` (`standards/VERSION` `0.22.0` → `0.23.0`)

- **Standard `13.6` (`standards/13-concurrent-agents-and-working-memory.md`):** track every
  multi-step prompt in the active session's tasklist, add follow-up work expected to take more
  than about one to two minutes to that list, and never write to another session's tasklist.
- **`standards/skills/concurrent-agents/SKILL.md`:** align its tasklist reminder with the
  active-session scope and follow-up trigger.

## [0.22.0] — 2026-12-16

### Added — `standards/` (`standards/VERSION` `0.21.0` → `0.22.0`)

- **Standard `20` (`standards/20-single-route-quota-pool-on-a2a.md`):** a quota pool (provider subscription or usage cap) must only be reachable via a single route on the A2A network; open multi-provider harnesses must not route to, or be listed on A2A for, a subscription that already has its own harness or CLI peer. Estate-specific peer and provider names stay in the estate routing source of truth.
- **`standards/skills/single-route-quota-pool-on-a2a/SKILL.md`:** agent skill projection for Standard 20, indexed in `standards/skills/README.md` and `apply-engineering-standards`.

## [0.21.0] — 2026-12-07

### Added — `standards/` (`standards/VERSION` `0.20.0` → `0.21.0`)

- **Standard `06` (`standards/06-review-standards.md`):** added **Automated PR review and
  comment remediation** — every PR passes through the configured automated PR review gate
  before merge; comment remediation is routed to the best available low-cost or free-tier
  agent; each valid comment gets its own focused commit, all pushed in a single push;
  declined comments receive a thread reply explaining why; addressed or replied-to review
  threads are resolved once pushed so open threads track only unaddressed items.

## [0.20.0] — 2026-12-05

### Added — `standards/` (`standards/VERSION` `0.19.0` → `0.20.0`)

- **Standard `10.14` (`standards/10-repository-and-worktree-layout.md`):** restored the
  "No code outside its own repository — ever" rule body (`standards/no-code-without-repo-20261106`)
  and aligned the `10.11` checklist references (`(10.14)`).

### Fixed — repository (not vendored)

- **`AGENTS.md`:** updated stale `perseus_memory` / `perseus_mneme` MCP tool names to
  `perseus` / `perseus_vault_*` (`repair-a2a/detached-bbe5e779`).

## [0.19.0] — 2026-12-05

### Added — standards (vendored; `standards/VERSION` `0.18.0` → `0.19.0`)

- **`standards/19-git-strategy-and-agent-guardrails.md`:** loss-proof Git operating model across
  cloud remotes, agent execution hosts, and developer workstations; worker command allowlist and
  hard-blocked commands; mandatory global Git safety configuration (`gc.pruneExpire`,
  `gc.reflogExpire`, `gc.reflogExpireUnreachable`, `pull.ff`, `fetch.prune`, `core.autocrlf`);
  isolated sibling worktrees with single serialized integrator; and the 6-step safe convergence
  playbook.
- **`standards/skills/git-strategy-and-agent-guardrails/SKILL.md`:** agent skill projection for
  Standard 19, indexed in `standards/skills/README.md` and `apply-engineering-standards`.

### Added — repository (not vendored)

- **`git-governance/`:** drop-in enforcement scripts (`agent-git-guard.sh`, `agent-worktree.sh`,
  `integrator-gate.sh`, `gh-protect-master.sh`, `git-converge-audit.sh`,
  `Invoke-GitConvergeAudit.ps1`, `git-legacy-converge.sh`, `Invoke-GitLegacyConverge.ps1`),
  `.gitattributes`, and `README.md`, scrubbed for public publication and aligned with Standard 10
  sibling worktree layout.

## [0.18.0] — 2026-12-04

### Added — `standards/`

- Standard `00` requires every agent to act as a manager, router, or orchestrator and delegate
  implementation through the A2A front door, with no role exceptions; agent instructions must
  match, and agents must respect the human decision-maker's away status and quiet hours.
- Standard `17.1` points to standard `00` for role and delegation requirements.
- The `response-and-collaboration` and `agent-execution` skills route agents to the manager-only
  rule in standard `00`.

## [0.17.0] — 2026-11-30

> **Minor — `standards/VERSION` `0.16.1` → `0.17.0`.** Rules are added for session-long
> standards upholding, pointer-based standards sync, concurrent cloud work, the cloud
> branching outage path, and PR ancestry/prune discipline. Repository packaging that
> already shipped beside these versions (branch-location guard; standards-sync push
> safety) is recorded here so the GitHub release for `v0.17.0` matches what `main`
> carries. Nothing written under `0.16.1` becomes invalid.

### Added — `standards/`

- Standard `00` requires every agent to uphold the applicable standards throughout a session.
- Standard `16` makes pointers the retrieval model for standards and agent contextual memory.
  Each agent checks its own revision checkpoint and applies the standards delta at session start.
- Standard `13` requires cloud sessions to account for overlapping repository work and verify
  shared refs before publication. Local sessions use orchestrator assignments where available.

- Standard `10` defines the cloud branching exception during a verified local-server
  outage, including remote branch ancestry and the pull request publication path.

- Standards `03` and `10` require branching from the verified integration tip,
  preserving commit ancestry through a default-branch PR, and safely pruning
  completed and superseded PRs.

### Added — repository (not vendored; `standards/VERSION` unchanged by these items)

- **`branch-location-guard/`:** shareable fail-closed git hooks enforcing Branching
  location via original `Get-Decision` (outside-base, wrong-depth, root leaf,
  git-dir==common-dir; original reason strings; `-Hook`; undecidable fail-closed;
  `BRANCH_GUARD_BASE` only; `BRANCH_GUARD_MODE` enforce|log|no-branch;
  `BRANCH_GUARD_ROOT_NAME`; original `BRANCH_GUARD_LOG` shape; WSL translation; POSIX
  fallback; pre-push `cat >/dev/null`; `Install-BranchGuard.ps1` with
  `.prev-YYYYMMDD` keep / `.pre-branch-guard` restore; GitHub audit; original five
  Pester cases + extensions; `ROLLOUT.md`). Hooks dormant until local
  `core.hooksPath=.githooks`.
- **`AGENTS.md`:** Branching location rule pointing at the guard package (env-var base,
  no hardcoded drive path).

### Fixed — repository (not vendored; `standards/VERSION` unchanged by these items)

- **`.github/workflows/standards-sync.yml` template:** the push step used
  `git push --force-with-lease` against a `standards-sync` ref the checkout never fetched, so
  every run after the first was rejected and downstream copies stopped receiving sync PRs.
  Each version now gets its own branch, `standards-sync-<to-version>`, pushed once and never
  force-pushed, so the workflow no longer rewrites published history (standard 03). A rerun
  for the same version reuses the branch and fails if its `standards/` differs. A closed PR
  for that version is not reopened. A newer version's PR closes the older open sync PR and
  keeps its branch. A `concurrency` group stops two runs racing to create the same branch.
- **`.github/workflows/standards-sync.yml` template:** the checkout now pins
  `ref: ${{ github.event.repository.default_branch }}`. A manual dispatch from a feature branch
  used to build `standards-sync` from that branch, so the standards-only sync PR carried its
  unrelated commits.

## [0.16.1] — 2026-11-27

> **Patch — `standards/VERSION` `0.16.0` → `0.16.1`.** No rule was added, removed, or
> tightened. The standards set gains an agent-skill projection. A repository that does not
> load the skills remains compliant.

### Added — `standards/`

- `standards/skills/` — one `SKILL.md` per standards file, plus the router
  `apply-engineering-standards`. A skill is the trigger and the order of work. The numbered
  file stays the rule. The projection is vendored with `standards/` because that is the tree
  the sync already mirrors. See [`standards/skills/README.md`](standards/skills/README.md).

### Changed — repository (not vendored)

- `scripts/Test-StandardsIntegrity.ps1` — every standard has one skill; a skill opens with
  frontmatter and still carries the vendoring header.
- `scripts/Link-StandardsSkills.ps1` — links each skill into a harness directory. Never copies.
- `README.md`, `AGENTS.md`, and `templates/AGENTS.md.template` point at the projection.

## [0.16.0] — 2026-11-26

> **Minor — `standards/VERSION` `0.15.0` → `0.16.0`.** Adds **No stray branches** (10.12) and
> **Conventions first** (00); wire-through in 03 and 07.

### Added — `standards/`

- `standards/10-repository-and-worktree-layout.md` — **No stray branches (10.10):** trunk-only
  (no-branch) repositories never receive non-default branches from an agent; bypass/admin
  rights are not permission. Other repositories keep branches only as Repos-layout worktrees
  beside `root/` plus `fully-merged`; no parking branches. Exceptions only from the sole
  exception authorizer named in `AGENTS.md`, given directly. Cross-links the branch-location
  guard as local enforcement.
- `standards/00-response-and-collaboration.md` — **Conventions first:** before any other work,
  conventions must be **known and observed** (especially git); documented-but-ignored is a
  violation; if missing, the only allowed work is a draft PR that documents them; exceptions
  require direct authorization from the sole exception authorizer named in `AGENTS.md`
  (not relayed by agent/bot/bypass/tool).

### Changed — `standards/`

- `standards/03-engineering-hygiene.md` — Git bullet pointing at 10.10.
- `standards/07-repo-layout.md` — `AGENTS.md` must record the conventions an agent needs before
  starting; missing → Conventions first.

### Added — repository (not vendored)

- Kit `AGENTS.md` and `templates/AGENTS.md.template` carry the standing rules, name Richard as
  sole exception authorizer (direct only), and list this estate's no-branch instances; point at
  the branch-location guard package (draft
  [PR #39](https://github.com/RichardvZyl/engineering-standards/pull/39)) for Rule A enforcement.

## [0.15.0] — 2026-11-22

> **Minor — `standards/VERSION` `0.14.0` → `0.15.0`.** Standard 13 gains the running-tasklist rule.

### Added — `standards/`

- `standards/13-concurrent-agents-and-working-memory.md` — **Running tasklist (13.6):** an agent keeps a single tasklist for work larger than one prompt and updates it in place as each step completes, so interrupted work is recoverable without redoing it.

## [0.14.0] — 2026-11-22

> **Minor — `standards/VERSION` `0.10.0` → `0.14.0`.** Standard 03 gains a "Deletion is recoverable" rule: permanent deletion is not a default action; files and directories go to the platform's recoverable-destruction facility (Recycle Bin / Trash) unless the change is explicitly requested as unrecoverable and recorded.

### Changed — `standards/`

- `standards/03-engineering-hygiene.md` — added "Deletion is recoverable": preferred deletion goes through the platform's recoverable-destruction facility; force-rm is not a default; agent harnesses should block permanent-delete commands and route deletion through a recoverable helper.

## [0.12.0] — 2026-11-20

> **Minor — `standards/VERSION` `0.11.0` → `0.12.0`.** Standard 10 now forbids switching the branch checked out in `root/`, requires a sync with `origin` before any create, read, update, or delete, and limits exploration of a repository to `root/` unless the task is about the worktrees.

### Added — `standards/`

- `standards/10-repository-and-worktree-layout.md` — **Sync `root/` with `origin` before any create, read, update, or delete** (10.9). Fetch, then fast-forward the base to the remote's default branch. Stop if it will not fast-forward. A stale base is the wrong repository.
- `standards/10-repository-and-worktree-layout.md` — **Exploring a repository reads `root/` only** (10.10). Sibling worktrees are unmerged work. Read one only when the instruction names it, or when the task is about the worktrees themselves, such as cleaning every working branch.

### Changed — `standards/`

- `standards/10-repository-and-worktree-layout.md` — **`root/` stays on the default branch.** The branch checked out in the base is the remote's default branch (`main` or `master`; read it from `origin/HEAD`). `git switch`, `git checkout` of another branch, and `git checkout -b` are forbidden in `root/`. A new branch is a sibling worktree created from `origin/<default>` after the sync, and that command does not change the branch in the base. The repository directory is named after the repository.
- `standards/03-engineering-hygiene.md` — the worktree bullet now points at those three rules instead of leaving `git checkout -b` available in the base.

## [0.11.0] — 2026-11-17

> **Minor — `standards/VERSION` `0.10.0` → `0.11.0`.** A rule is added. Nothing written under `0.10.0` becomes invalid. Lands after `0.10.0` (standard 17, PR #25); if this PR merges first, swap the two version numbers instead. The review checklist that was 16.12 is now 16.13.

### Added — `standards/`

**File handover when the team's board or coordination tool is unreachable.** Merged into `standards/16-working-memory-protocol.md` as **16.12**, not added as a new file. While the board can be reached, shared job status stays on it. When it is down, agents keep a durable shared handover — `context.md` (goal, where the plan and job status live, a tick list, an update log), `todo/` (one file per open item, with the pointers and a notes section), and `done/` (one file per finished topic; trimming moves detail here and does not delete it). Every open bullet points at its `todo/` file. Thin files are filled in. When the board returns, status is synced back and the sync is recorded; the files stay as the outage record and stop being a second live checklist. No secrets.

Kept by cross-reference rather than restated:

- **16.1** — the board remains a failed *working-memory* surface when it is an unamended snapshot. 16.12 is the substitute for the coordination tool, and that substitute is amended.
- **13.1 / 13.2** — one writer per handover file (`context.md`, each `todo/` file, each `done/` file) and whole-file rename-into-place. One sentence in 13.1 says the handover is not a shared-write exception. 13.6 is unchanged; 16.13 carries the handover checks.
- **14.4** — the handover is not scratch and does not go under `.temp/`. One paragraph in 14.4 and a 14.6 checklist line.
- **16.5** — `done/` follows the existing drain rule (move, do not delete, record why). It is not a second copy of that rule.
- **04** — an existing planning document stays the source of truth for items it owns; `context.md` points at it.
- **09, 12, 16.2.2** — no absolute path, no secrets. Cited, not rewritten.

## [0.10.0] — 2026-11-22

> **Minor — `standards/VERSION` `0.9.0` → `0.10.0`.** Standard `18` is added; standards `03`, `07`, `10`, `11` and `14` gain operational stacked-PR merge-order rules; standard `10` §10.8 adds "no code outside its own repository, ever"; and an A2A-outage recovery exception is recorded for the Grok CLI.

### Changed — `standards/`

**Stacked PR merge order and `fully-merged` creation.** Standard `03` expands **Sequence PRs by containment** into operational stacked-PR rules: upper PR bases the branch below; merge oldest-first; rebase or retarget after the lower merges; do not close or delete an upper branch while it still has unique commits; failure modes include unclean revert and unique work falling off. Standard `10` §10.8 requires creating `fully-merged` as a fast-forward of the remote default trunk when it is missing on repositories that accept feature work or publish integration, and exempts trunk-only repositories whose recorded policy forbids non-trunk local branches. Planning note: [`docs/planning/2026-11-18-stacked-pr-merge-order.md`](./docs/planning/2026-11-18-stacked-pr-merge-order.md).

**Standard `10` §10.8 — no code outside its own repository, ever.** A repository's runnable code lives only in that repository; a long-running service starts from a merged release build of its repository, not from an unmerged worktree or a hand-patched copy. Recorded exception: when A2A is down, bots run the Grok CLI directly (`E:\Tools\npm-global\grok.ps1`) rather than through A2A, and only to restore A2A.

### Added — `standards/`

> Number **18** (not 17): sibling branch `standards/17-agent-execution` already claims `17-agent-execution.md` on origin; this line keeps the permanent-number rule collision-free.

**Standard `18` — deploy artifacts are not source.** Earned when a published content-addressed release was edited in place because the deploy tree still looked like a TypeScript project. Names six conventions: **Deploy layout is not a repository**, **GENERATED banner and refuse-to-start**, **Read-only deploy tree**, **Config vs code separation**, **BUILD provenance**, and **Publish-only path**. Source stays under `${dev-root}/repositories` on `fully-merged`; runtimes consume minified, mildly obfuscated bundles with `BUILD.json` and a hard launcher refusal when the tree looks like source. ADR [`0001`](./docs/adr/0001-deploy-artifacts-are-not-source.md) records the options.
## [0.10.0] — 2026-11-17

> **Minor — `standards/VERSION` `0.9.0` → `0.10.0`.** Rules are added. Nothing written under
> `0.9.0` becomes invalid.

### Added — `standards/`

**Standard `17` — agent execution.** How an agent runs work, published in a file the work is
checked against. The obligations had been stated in conversation, which is the condition
`17.1` exists to forbid. They are one subject, so they ship as one standard. Hygiene (`03`),
evidence (`11`), working-memory writes (`13`), file placement (`14`), and the memory-surface
rule (`16`) keep their own jobs; `17` points at them and does not restate them.

- `standards/17-agent-execution.md` — **rules in checked files, script first, completion by
  notice, long work detached.** 17.1: a rule an agent must follow lives in a file the work is
  checked against; chat and memory are not that file. 17.2 is the script-first rule, carried
  verbatim: prefer a script whenever it is meaningfully cheaper than performing the work by
  inference and the model's only role is to interpret or act on the script's output; the
  script runs to completion without being interrupted by new messages, leaves no residual
  process, window, or file beyond its explicit report, and includes an explicit completion
  signal (exit code plus a final status line, a well-known report file, or an equivalent
  machine-readable marker). Fallback is the next-cheapest reliable method, and only after the
  script fails or is clearly unsuitable. 17.3: the agent is notified when the script finishes
  and does not poll. A harness that can start a background command with no model attached
  does so and delivers the notice; the agent then reads only the summary. Any other harness
  gets a done marker or report plus a completion message. The summary is that named signal,
  which is 11.3 and 11.7 applied to job completion. 17.4: work that can outlive the turn runs
  detached from the shell and the chat, so neither a message nor a disconnect interrupts it.
  The job writes an ETA line and, on finish, a `.done` marker under
  `${dev-root}/.temp/<task>/`, as the single writer, by rename into place (13.1, 13.2). A
  reconnect check, itself detached, is scheduled from that ETA at the last 30%, 20%, 10%, and
  0. A five-minute loop is the schedule this rule refuses. Each look exits; a checkpoint that
  came due while disconnected runs when the connection returns; a dead job is resumed. The
  ETA stays in the report, because 09 forbids copying a volatile number into a durable
  document. When the operator returns and starts work, the job is finished or already resumed.

### Changed

- `README.md` — the standards-set index gains the `17-agent-execution.md` row. The row names
  the owner. It is not a second statement of the rules.

## [0.9.0] — 2026-11-05

> **Minor — `standards/VERSION` `0.8.1` → `0.9.0`.** Standard 00 gains the structured architecture-brief output style and canonical example; standard 04 and the WTDR template require fully qualified category names plus claim glosses on every identifier citation.

### Added — `standards/`

- `standards/00-response-and-collaboration.md` — **Output structure and formatting**, plus a canonical example response: lead with the verdict or action taken (1–2 sentences, no conversational preamble or tool narration), link every file and symbol by basename/relative path with `#Lstart-Lend` line ranges, separate diagnosis/taxonomy/proof under `###` headings and Markdown tables, show concrete verification proof after every edit, fully qualify and gloss every planning or decision identifier, and close with a single crisp decision or next step.
- `standards/04-documentation-layout.md` — **Citing identifiers in prose and chat — fully qualified name plus claim gloss**: every mention of an identifier (`W`, `T`, `D`, `PD`, `R`, `H`, `B`, `ADR NNNN`, or a document-declared category) must carry its fully qualified category name and a one-line claim gloss in brackets (e.g. `Workstream W5·Task T3 (<claim>)`, `Blocker B1 (<claim>)`, `Architecture Decision Record ADR 0004 (<claim>)`).

### Changed — `templates/`

- `templates/docs/planning/WTDR-item-prefix-convention.md` — added the `Fully qualified name` column and cited-form examples (`Workstream W1 (<claim>)`, `Task T1 (<claim>)`, `Decision D-01 (<claim>)`, `Risk R1 (<claim>)`, `Follow-up §H.6 (<claim>)`, `Blocker B1 (<claim>)`) to the category definition table.

## [0.8.1] — 2026-10-30

> **Patch — `standards/VERSION` `0.8.0` → `0.8.1`.** Wording only; nothing that was compliant under `0.8.0` stops being compliant.

### Fixed — `standards/`

**One writer per file, not one file per agent.** `standards/13` 13.1 and `standards/16` 16.4 said each agent writes *exactly one* working-memory file, while 16.5 drains closed items into a second, per-agent file under `completed/` and 16.8 already said every file has exactly one writer, `completed/` included. The rule was always single ownership. 13.1 now states it as one writer per file and names an agent's own files (its working file and any paired drain file). 16.4 and the 16.12 checklist now allow the working file plus its matching `completed/` drain file, both named from the agent's identity and session nonce.

## [0.8.0] — 2026-10-26

> **Minor — `standards/VERSION` `0.7.0` → `0.8.0`.** Standard 10 gains the session-state location, and standards 03, 07 and 10 now require the same worktree layout.

### Fixed — `standards/`

**Worktrees sit beside `root/`, and the texts that said otherwise now say so.** `standards/03` prescribed `git worktree add .agents/worktrees/<branch>` and `AGENTS.md` listed `worktrees/` under `.agents/`, both nesting a worktree inside the checkout. The layout is: the repository directory holds the base checkout in `root/` and every worktree as a direct sibling beside it — `<repo>/root/` and `<repo>/<worktree-name>/` — and nothing else. `standards/03` now gives `git worktree add ../<worktree-name>` from the base, `AGENTS.md` no longer claims `worktrees/` for `.agents/`, `standards/07`'s shape diagram is labelled the shape of a *checkout*, and `standards/10` 10.1 carries the explicit `${repos_root}/{repository_owner}/{repository_name}/` pattern with a worked example and the forbidden placements (`.agents/worktrees/`, inside `root/`, a `worktrees/` container, outside the repository directory). The repository directory also holds the shared resources that outlive branch switches — a local package feed and agent session state under `.session/{provider}/{model}/{session-id}/` (never AppData); both are covered by new 10.7.

## [0.7.0] — 2026-10-01

> **Minor — `standards/VERSION` `0.6.0` → `0.7.0`.** Rules are added; nothing written
> under `0.6.0` becomes invalid.

### Added — `standards/`

**Standards `09` through `16`, and the preventive half of `08`, earned from one repository migration.**
Each was written from a wrong answer that
looked right at the time, which is why every entry below carries the reasoning and not only the
title — the reasoning is the part that makes a rule stick.

- `standards/08-keeping-documents-current.md` — **"write what will still be true"**, the preventive
  half of the existing rule. The old rule says a closure must sync every surface that assumed the old
  state; this says do not write the sentence that will need the sync. Counts, exhaustive rosters and
  versions restated in a second place are claims with expiry dates, and they fail silently — no build
  breaks when they drift, so they rot while still reading authoritatively and a reader cannot tell a
  current figure from a stale one. Carries the substitution table (count → shape, roster → the rule
  that decides membership, restated value → pointer), the one-question test — *would adding one
  ordinary new thing make this false?* — and the two numbers that are correct and stay: a figure in a
  dated record, where freezing it is the point, and a threshold that drives behaviour, where the
  number *is* the rule.

- `standards/09-durable-references.md` — **no absolute paths, no volatile numbers.** Both rules exist
  because a written-down fact outlives the conditions that made it true, and a stale fact is worse
  than an absent one because it gets believed. An absolute path is silently wrong after any relocation
  rather than loudly broken, so it survives review and fails later. Scoped to every artefact a human
  or agent may read as authoritative, durable agent memory included; run logs are deliberately out of
  scope, because freezing one moment is their whole purpose.

- `standards/10-repository-and-worktree-layout.md` — **the base checkout is named `root`, worktrees
  are its siblings, and the base is never worked on directly.** The base exists to track and
  synchronise with the remote; work happens beside it. Settles, once, which directory is safe to
  commit in.

- `standards/11-evidence-and-verification.md` — **"absence from a page is not absence".** A
  paginated, truncated or filtered reply is evidence about *that reply*, not about the set it came
  from, so no absence may be concluded from it. Read the truncation signal — `hasMore`, `nextCursor`,
  a `totalCount` larger than the items returned — **before** the contents, because the content is
  more interesting than the envelope and so the envelope is what gets skipped. Confirm absence by
  addressing the thing directly, by name or identifier or path: a direct request gives a definite
  answer, whereas failing to find something in a list only tells you about the list.

  Distinct from 11.1, and that distinction is the reason it earns a section: there the harness
  misled you, here the tool answered **accurately and completely** and the error was entirely in the
  reading. A default page size was chosen by whoever wrote the interface for their own convenience,
  and a page boundary falls wherever the data happens to sort — so an entire category can sit just
  past it with nothing in the output hinting at that. It bites hardest on the claims most worth
  getting right: a capability is missing, a file is gone, a record was never written, a server is not
  loaded, a dependency is absent. All five are claims about a *set*, and all five get made from one
  page. Carries the worked example that produced it, in which a catalogue reply of twenty entries
  next to `totalCount: 225` and `hasMore: true` was read as proof that a server did not exist.

- `standards/11-evidence-and-verification.md` — **what counts as proof.** Verify from the correct
  harness: a check run from the wrong place fails for reasons unrelated to the thing being checked,
  which once reported an entire set of good backups as broken. Look for a rename before concluding a
  file is absent. Never infer from an adjacent line. Confirm a dry run's destination. A snapshot is
  never the source of truth. And the one that cost the most: **a successful bind is not proof of
  reachability** — a process can hold a socket that nothing can actually reach.

- `standards/12-data-handling-and-boundaries.md` — **databases, boundaries and secrets.** Never copy
  an open database; never put one across an interoperability boundary. Line-ending policy belongs in a
  committed attributes file, not a per-machine client setting that travels with the person instead of
  the repository. **Cleanliness can be a property of the platform you asked** — the same repository
  reports entirely different modified files depending on which side of a boundary you read it from,
  and that reading describes the asker rather than the repository. Ownership over exemption; secrets
  do not live in sandbox roots.

- `standards/13-concurrent-agents-and-working-memory.md` — **one writer per file, whole-file
  writes.** Concurrent agents sharing a working-memory file corrupt it by interleaving partial
  writes; the fix is ownership, orchestrator-issued session identifiers in the filename, and
  rename-into-place, not locking discipline nobody follows. Carries the
  detour rule and the reminder that a snapshot is not working memory.

- `standards/14-agent-working-directories-and-file-placement.md` — **where an agent puts things.**
  Provider working directories are links into one `agents/` folder, which makes the whole set
  enumerable, movable and backup-able instead of scattered through a user profile. Files worth
  keeping — only what standards 04, 05 and 07 do not already own — go in the active worktree's
  `documents/`; create a worktree if none exists, or use `${dev-root}/documents` when there is no
  repository work — and never a base checkout. Scratch goes to a `.temp/` subfolder and is deleted when
  the task finishes, because "later" does not arrive. Every location is expressed relative to a
  single configured development-root value, so a relocation changes one value and nothing else: that is
  how a standard about locations complies with 09 forbidding absolute paths, and the document says so
  rather than leaving a reader to spot the tension.

- `standards/16-working-memory-protocol.md` — **three working-memory surfaces and one ordered rule
  that picks between them.** Ask in order, first yes decides: would this still be true in a different
  repository six months from now (→ durable shared memory); does it describe work in flight across
  more than one repository (→ the initiative file); otherwise (→ that repository's context). Ordered so two agents
  agree, total so no fact has nowhere to go, and asked about the *fact* rather than about who found
  it. Carries the tie-breakers that actually come up, including the one that matters most: a durable
  convention discovered *during* cross-repo work goes to durable shared memory, because the finding
  outlives the initiative that produced it.

  The spine is the snapshot rule. Both obvious designs failed identically — materialised once, never
  re-derived. The rendered context file is overwritten wholesale on every prompt submission, so
  **agents never write it**; it surfaces agent state by naming the directory, never by restating the
  list, because a restated list is a second copy that goes stale the moment its owner amends the
  first. The task board is **recorded as failed, not qualified**: it shows the items that existed
  when work was scoped and never moves when a finding causes a detour.

  Writes are **single-writer-per-file** — one file per agent, named from its identity and an
  orchestrator-issued session nonce, never a timestamp, read all, write one. Copy-edit-merge-delete
  was rejected on two specific grounds: its merge is an unguarded read-modify-write, so concurrent
  merges silently discard one another, and a
  crash mid-merge leaves an orphan that no reader can classify. Files **accumulate across prompts**
  until items are completed out, never reset per prompt, and anything closed by a detour carries the
  drop reason as a required field.

  The **detour rule**: update your own file whenever a finding changes the remaining work, not only
  at prompt boundaries, because findings do not arrive on prompt boundaries. Amend with a one-clause
  reason, or close out with the reason it was dropped — and never leave an item silently wrong, which
  is the only state where the file actively misleads rather than merely being incomplete.

  Adds the tier that was missing: **cross-repository work in process**, which previously had nowhere
  to live — a wide migration would otherwise have become one partial copy of the same story per
  repository. Its progress is **derived, never stored**: no percentage, no counts, no "N of M", because
  a stored figure is the same defect in miniature. And it inherits the one-way dependency from
  standard 15 — an initiative may reference a repository's context, but a repository's context must
  never reference an initiative, so archiving an initiative breaks nothing.

  Its single-writer section **defers to standard 13** for the mechanism rather than restating it: the
  session identifier is an orchestrator-issued nonce and not a timestamp, writes are renamed into
  place, and reconciliation is a reader's job. Stated explicitly because an earlier draft named the
  file from a session *start*, which is a timestamp and therefore contradicted 13.1 rather than
  merely omitting it. Where the two appear to differ, 13 governs.

- `standards/15-workflow-and-plan-pair.md` — **recurring work produces a workflow *and* a plan, and
  the dependency runs one way.** The plan may reference the workflow; the workflow must never
  reference the plan. The workflow is durable and the plan is disposable, so a workflow pointing at a
  specific plan rots the moment that plan is completed or deleted — losing reusability, the only
  property it had. This is the documentation form of the snapshot rule already in this set: the thing
  that must survive cannot depend on the thing that is meant to go stale. Producing only a plan is
  the failure mode, because the knowledge then dies with the task.

### Added — templates/

Suggestion-only notes for optional agent tooling — APM, agentrc, AGT, and
Perseus/Vault. Seeded once, never synced. `standards/` is unchanged and does
not require any of them.

Perseus/Vault is **optional for consumers**. This kit repo may still use
Perseus as its own project tooling; that is project context, not a mandate.

- `templates/AGENTS.md.template` — Optional: Perseus / Vault (delete if the
  host does not have the stack). Tiny optional-tooling pointer for APM,
  agentrc, AGT as well.
- `templates/perseus/` — optional `context.md` / `pack.yaml` seed.
- `templates/docs/ai/perseus-vault.md` — recommended wiring only when present.
- `templates/docs/ai/optional-agent-package-manager.md` — APM as watch-list or
  third-party side channel; never a second writer on a live canonical tree.
- `templates/docs/ai/optional-agentrc.md` — readiness scores may mis-score
  junctioned/vendored setups; do not overwrite authored `AGENTS.md`.
- `templates/docs/ai/optional-runtime-agent-governance.md` — AGT for money,
  send-on-behalf, destructive tools, fleets; not required for everyday coding
  agents with host-level review. Pilot one host first.

## [0.6.0] — 2026-09-17

### Added — `standards/` (v0.6.0)

**Five git discipline rules that the session-sync gap exposed.** The existing rules
covered what to write into history; these cover how to handle the branches, the
working tree, and unfinished work around it.

- `standards/VERSION` — `0.5.0` → `0.6.0`. Minor: five rules added. Nothing written
  under `0.5.0` becomes invalid.
- `standards/03-engineering-hygiene.md` — five additions to the **Git** section:

  **Branch deletion safety.** A branch is only safe to delete once `git merge-base
  --is-ancestor` confirms it carries zero unique commits. Use `git branch -d`, never
  `-D` (let git refuse rather than force-lose work). Record the SHA of anything deleted
  so it remains recoverable from the reflog.

  **PR containment sequencing.** Work out the containment DAG across every branch pair
  (`git merge-base --is-ancestor`) before opening PRs. Open them oldest-first along it.
  A PR merged out of order cannot be cleanly reverted — the merge record prevents
  re-merging silently once the branch is reverted.

  **Stash discipline.** Resolve every stash before the session ends — pop it, or commit
  it. Inspect first with `git stash show --include-untracked --stat`; a stash holding
  only git-ignored local files can be popped and dropped. A parked stash is uncommitted
  work that the next session will not know about.

  **Agent sessions work in a worktree.** An editor holding `.git/index.lock` blocks
  every index-writing command in that repository, and an agent reached through a sandbox
  frequently cannot clear the lock. A worktree under `.agents/worktrees/` has its own
  index and HEAD against the same object store, so the collision cannot arise — and a
  human's in-progress work cannot be swept into an agent's commit.

  **`core.fileMode` off, `.gitattributes` vendored unedited.** A repository read through
  a second filesystem — container mount, WSL, network share — otherwise reports every
  tracked file as rewritten on line endings and mode bits, which is indistinguishable
  from real uncommitted work and is exactly what `git add -A` commits.

## [0.5.0] — 2026-08-29

### Added — `standards/` (v0.5.0)

**Closing something is not done until every document that assumed the old state moves with it.**
Ownership was already defined; nothing said what maintaining it costs at the moment state
changes.

- `standards/VERSION` — `0.4.0` → `0.5.0`. Minor: a rule is added. Nothing written under `0.4.0`
  becomes invalid, but a repository that closed items without sweeping now has debt it can see.
- `standards/08-keeping-documents-current.md` — new standard. The rule, the surfaces a closure
  obliges, generated views as views rather than sources, the stale-reference sweep keyed on the
  identifier [`04`](./standards/04-documentation-layout.md) makes permanent, the commit
  convention that records the sync, and the `TODO(...)` debt marker for a surface that genuinely
  cannot be updated in the same commit.

  The marker is deliberately narrow. It covers a generator that will not run, not a decision to
  finish the sync later — that deferral is the failure the standard exists to prevent.

- `README.md` — the standards table gains its row.

## [0.4.0] — 2026-08-27

### Added — `standards/` (v0.4.0)

**Cost to reverse is a first-class field on every ADR**, not only the admission test and a column
in the options table.

- `standards/VERSION` — `0.3.0` → `0.4.0`. Minor: a rule is added, and a record written under
  `0.3.0` is now missing a required field.
- `standards/05-decision-records.md` — new **Cost to reverse** section defining the scale
  `Reversible | Costly | One-way`, and the header field carrying it with a clause naming what
  makes it that. The admission test is restated against the scale: anything above `Reversible`
  needs a record.

  Four rules keep the field honest. Rate the **shipped** state rather than the branch, because a
  clean revert today is a backfill the moment it reaches production. The header rating is of the
  **chosen** option and must match that option's row in the table — a header and a table that
  disagree leave the reader unable to tell which is wrong. A `One-way` record names its **escape**
  in Consequences, so the next reader inherits the exit rather than rediscovering there is none.
  And the rating is **never edited as costs rise** with accumulated data: it records the cost as
  at the decision date, and correcting it would destroy the evidence of what was known then. A
  decision that has hardened past its rating is a new record, not an amended one.

- `templates/docs/adr/README.md` — index gains a **Cost to reverse** column, and the instruction
  to read the `One-way` rows first: they are the constraints the codebase has already committed
  to, and the rest is context that can wait.
- `templates/docs/adr/0001-example.md` — header field filled in as a worked example; the chosen
  option marked in the options table so the match between the two is visible.
- `templates/PULL_REQUEST_TEMPLATE.md` — cost-to-reverse prompt under Blast radius, so the
  question is asked at review time and not only when someone remembers an ADR is due.

**Records predating adoption.** No repository consumed `0.3.0`, so nothing is upgrading between
versions — but a repository adopting these standards may arrive with ADRs of its own. Backfill a
rating only where the answer is still knowable from the record. Where it is not, leave the field
absent: a missing rating reads as unknown, an invented one reads as fact.

## [0.3.0] — 2026-08-13

### Added — `standards/` (v0.3.0, the initial set)

Nothing has been released to a consuming repository yet, so this is the first version any
downstream repo will ever see — one block rather than a `0.1.0` → `0.2.0` → `0.3.0` history
describing states that only ever existed upstream.

- `standards/VERSION` — `0.3.0`.
- `standards/00-response-and-collaboration.md` — density not brevity; where to go wide; the
  calls that are never decided silently (public contract, architecture shape, data integrity).
- `standards/01-architecture-defaults.md` — multi-tenancy as a first-class concern, read/write
  separation, result types for expected failure, idempotency for money, designing for contention.
  Departures are recorded as ADRs rather than argued per review.
- `standards/02-database-standards.md` — **the rules**: exact types for money, tenant predicate on
  every scoped query, isolation stated never assumed, SARGability, deliberate indexing including
  last-page insert contention, partitioning and archival, migrations, and verification from the
  plan rather than intuition. Links the review baseline; does not restate it.
- `standards/03-engineering-hygiene.md` — style settled by configuration, git discipline, secrets,
  compliance as a design constraint, real-database testing, dependencies.
- `standards/04-documentation-layout.md` — where documents live, and **planning item
  identifiers**: one identifier per item, assigned by the document that defines it; identifiers
  are permanent and never renumbered; downstream documents cite the owning document's identifier
  rather than minting a parallel scheme; where two schemes already exist, the mapping is recorded
  in the owning document with each row marked confirmed, inferred or unknown, rather than resolved
  by assertion.

  Written in response to a real failure: a backlog acquired a second identifier scheme in a
  session handoff, and a later session could not tell which items the handoff's numbers referred
  to. The rules are shaped by that.

  This was the first file written under `standards/`, and it establishes the **read-only
  vendoring header** that every other file in the set opens with verbatim.
- `standards/05-decision-records.md` — ADRs in `docs/adr/`, required by **cost to reverse** rather
  than importance; options-considered is mandatory; superseded never edited or deleted.
- `standards/06-review-standards.md` — the two axes (Standards and Spec) kept deliberately
  unmerged, and the order in which missing something is expensive. Points at the database review
  baseline rather than duplicating it.
- `standards/07-repo-layout.md` — directory shape, naming, and the strict conventions/context
  division that lets this repository be public.
- `standards/reference/dotnet-sql-baseline.md` — the .NET/SQL review checklist, previously
  reachable only through a machine-local skill directory, and part of the synced set from the
  outset.

  **Why it lives here.** `02` owns the rule; the baseline owns the detection procedure for that
  rule. Kept in separate repositories nothing would make them drift visibly: `02` could tighten a
  rule while the checklist that catches breaches of it stayed put, and no PR would show the gap.
  Vendored together, a rule change and its detection change land in the same sync and are covered
  by the same `VERSION`.

  **Why `reference/` and not `08`.** It is not a peer of the numbered standards. `02` says what
  must be true; this says how to notice that it is not. Numbering it would collapse a distinction
  `06` is explicit about.

  Two lines describing the review harness — how the file is fed to a sub-agent, and a named
  tooling profile — were left behind in the skill that owns that behaviour. They were mechanism,
  not convention.

### Added — sync machinery

- `scripts/Sync-Standards.ps1` — mirrors `standards/` from upstream, deletions included, so the
  local set cannot accumulate files upstream has retired. Resolves its target and **refuses to
  run if it is not inside the repository root**; never commits, pushes or merges. Tested against
  a fixture upstream: added/changed/removed files, idempotent re-run, `-WhatIf` leaving disk
  untouched, an unrelated file outside `standards/` verified intact, and a bad ref failing loudly.
- `.github/workflows/standards-sync.yml` — copied into consuming repos. Weekly cron plus
  `workflow_dispatch`; opens or updates a single `standards-sync` PR, never auto-merges. Fetches
  the sync script from upstream at run time rather than vendoring it, so a fix to the script
  reaches every consumer without needing its own sync.
- `.github/workflows/verify-standards.yml` — runs here: PowerShell parse check, leak guard,
  integrity check, and a pull-request gate failing any change to `standards/**` that did not bump
  `standards/VERSION` — without the bump the change lands downstream with no version signal.
- `scripts/Test-StandardsIntegrity.ps1` — vendoring header on every standard, valid semver,
  resolvable relative links, ADR index consistency. Excludes `templates/`, whose links are
  written to resolve after seeding and are correctly broken in place.

### Added — `templates/` (seeded once, never synced)

- `AGENTS.md.template` — project context plus the path → domain-doc routing table, and an
  explicit table for recording deliberate departures from a standard with the deciding ADR.
- `docs/adr/README.md` and `docs/adr/0001-example.md` — ADR index and a worked example written
  out in full rather than left as headings, because an empty template teaches the format but not
  the standard of evidence.
- `docs/ai/domains/_template.md` — domain vocabulary, invariants (each labelled with what
  enforces it, or nothing), boundaries, open questions and rulings.
- `PULL_REQUEST_TEMPLATE.md` — the two review axes, data-integrity and migration checklists,
  blast radius.

### Added

- Repository scaffolding: `.editorconfig`, `.gitattributes`, `.gitignore`, MIT `LICENSE`.
- `scripts/Test-NoProprietaryLeak.ps1` — CI guard enforcing the convention/instance boundary.
  Deny list is stored as SHA-256 digests so the guard does not publish the names it excludes.
  It scans what could actually reach the remote — `git ls-files --cached --others
  --exclude-standard`, tracked files plus untracked ones git is not already ignoring — rather
  than walking the filesystem, which reported gitignored local working state as a leak and so
  made the gate one you learn to dismiss. The walk survives as a fallback outside a checkout.
- `AGENTS.md` governing work on this repository.
