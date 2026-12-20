---
name: single-route-quota-pool-on-a2a
description: >-
  Enforce one A2A route per quota pool. Triggers: quota pool, A2A route, multi-provider
  harness, double-book subscription, single route per pool, provider subscription on A2A.
metadata:
  standard: standards/20-single-route-quota-pool-on-a2a.md
---

<!-- ─────────────────────────────────────────────────────────────────────────────
     VENDORED — READ-ONLY IN THIS REPOSITORY.
     This file is synced from the upstream engineering-standards repository.
     Local edits are overwritten by the next standards-sync pull request.
     Disagree with a rule? Change it upstream and let the sync carry it everywhere.
     ───────────────────────────────────────────────────────────────────────────── -->

# Single route per quota pool on A2A

The rule is [`20-single-route-quota-pool-on-a2a.md`](../../20-single-route-quota-pool-on-a2a.md).
Read that file before you act. This skill is the trigger and the order of work. If a line here
and the standard disagree, the standard wins — fix this skill upstream in the same change. Do not
grow a second copy of the rule.

## When

Adding or changing an A2A peer, directory card, harness provider pin, or any path that spends a
provider subscription or usage cap through the A2A front door.

## Also load

- [`response-and-collaboration`](../response-and-collaboration/SKILL.md) when the change is about
  how agents route work through the A2A front door.
- [`repo-layout`](../repo-layout/SKILL.md) when estate-specific peer or pool names belong in
  project or estate docs rather than in `standards/`.

Load those only when their descriptions match the task. Do not load the rest of the set.

## Apply, in this order

1. Name the quota pool (subscription or usage cap) the change would spend.
2. Confirm that pool already has at most one A2A route. If a dedicated harness or CLI peer
   already owns it, refuse a second path through an open multi-provider harness.
3. Update the estate routing source of truth for peer and provider instance names; keep this
   standard free of product-specific listings.
4. Verify directory cards and harness pins match the single-route map before publishing.

## Do not

- List or route an open multi-provider harness on A2A against a subscription that already has
  its own harness or CLI peer.
- Treat two peers drawing one subscription as two budgets.

## Done when

- [ ] The pool has exactly one documented A2A route, and no open multi-provider harness exposes
      a second path into that same subscription.
