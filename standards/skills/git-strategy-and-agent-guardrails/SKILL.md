---
name: git-strategy-and-agent-guardrails
description: >
  Enforce loss-proof Git strategy, command allowlists, global safety config, isolated sibling worktrees, serialized integration, and safe convergence across cloud, execution hosts, and workstations. Triggers: git guardrails, agent git, converge, prune, bundle backup, branch protection, integrator gate, agent-git-guard, public/private fork, upstream sync, private draft promotion, PII scan.
metadata:
  standard: standards/19-git-strategy-and-agent-guardrails.md
---

<!-- ─────────────────────────────────────────────────────────────────────────────
     VENDORED — READ-ONLY IN THIS REPOSITORY.
     This file is synced from the upstream engineering-standards repository.
     Local edits are overwritten by the next standards-sync pull request.
     Disagree with a rule? Change it upstream and let the sync carry it everywhere.
     ───────────────────────────────────────────────────────────────────────────── -->

# Git strategy and parallel agent guardrails

The rule is [`19-git-strategy-and-agent-guardrails.md`](../../19-git-strategy-and-agent-guardrails.md).
Read that file before you act. This skill is the trigger and the order of work. If a line here
and the standard disagree, the standard wins — fix this skill upstream in the same change. Do not
grow a second copy of the rule.

## When

Setting up agent Git runners, converging stale branches/worktrees, enforcing branch protection,
running parallel agents on a repository, checking whether a Git command is permitted, or
setting up open-source repository pairs and promotion gates.

## Also load

- [`repository-worktrees`](../repository-worktrees/SKILL.md)
- [`engineering-hygiene`](../engineering-hygiene/SKILL.md)

Load those only when their descriptions match the task. Do not load the rest of the set.

## Apply, in this order

1. Verify global Git safety configuration (`gc.pruneExpire=90.days.ago`,
   `gc.reflogExpire=180.days.ago`, `gc.reflogExpireUnreachable=90.days.ago`, `pull.ff=only`,
   `fetch.prune=false`, `core.autocrlf=input`).
2. Never run hard-blocked commands (`git prune`, `git gc --prune=now`, `git push --force`/`-f`,
   `git reset --hard`, `git clean -f`, `git branch -D`, `git tag -d`, `git update-ref -d`,
   `--no-verify`/`-n`, `-c`, `--git-dir`, `--work-tree`, direct commits to trunk).
3. Spawn one isolated sibling worktree per agent task from fetched `origin/<default>` rather than
   sharing a checkout directory.
4. For repository convergence, create and verify `--all` `.bundle` backups first, classify every
   unmerged branch (merge, selective reconcile, or `archive/*` tag), verify tests/syntax, then
   clean up merged refs with `git branch -d` and `git fetch origin --prune`.
5. Route integration through a single serialized gate (`integrator-gate.sh`) aligned with remote
   branch protection (`gh-protect-master.sh`).
6. For public/private repository pairs, apply standard 19.7: synchronize upstream inward by
   review, stage outward promotion in a private draft, verify prospective public history and
   metadata, and require owner approval tied to the exact revision before any public write.

## Do not

- Confuse `git fetch origin --prune` (safe remote-tracking pointer cleanup) with `git prune`
  (destructive object deletion).
- Force-remove a worktree or force-delete a branch before verifying reachability from
  `origin/<default>`, an `archive/*` tag, or a merged PR `headRefOid`.

## Done when

- [ ] Global safety defaults are active, worker `PATH` uses the guard wrapper where applicable,
      every worktree sits cleanly as a sibling of `root/`, and all convergence or PR gates pass.
- [ ] For outward promotion, the pre-publication scan and exact-revision private approval
      are verified; no private ancestry or metadata reaches the public branch.
