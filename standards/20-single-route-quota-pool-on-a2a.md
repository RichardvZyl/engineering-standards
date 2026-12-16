<!-- ─────────────────────────────────────────────────────────────────────────────
     VENDORED — READ-ONLY IN THIS REPOSITORY.
     This file is synced from the upstream engineering-standards repository.
     Local edits are overwritten by the next standards-sync pull request.
     Disagree with a rule? Change it upstream and let the sync carry it everywhere.
     ───────────────────────────────────────────────────────────────────────────── -->

# 20 — Single route per quota pool on A2A

- **Status:** Active
- **Recorded:** 16 Dec 2026
- **Applies to:** A2A network routing, peer directory entries, and harness provider configuration that draws a shared subscription or usage cap

A **quota pool** is a provider subscription or usage cap (included allowance, weekly or daily meter, or prepaid pass). An **A2A route** is a peer, directory listing, or harness provider entry that can spend that pool when invoked through the A2A front door.

---

## 20.1 One pool, one A2A route

**Rule.** A quota pool must only be reachable via a **single route** on the A2A network.

**Decided. Do not relitigate.** Open multi-provider harnesses must not route to, or be listed on A2A for, any provider subscription that already has its own harness or CLI peer. That subscription stays on its dedicated peer. The open harness does not expose a second path into the same pool.

**Why.** Two A2A routes into one subscription double-book the same quota, hide which peer spent it, and make a hard cap look like spare capacity.

**Practice.**

- Inventory each subscription or usage cap as one pool. Name the single A2A peer (or single named route) that may draw it.
- When a provider already has a dedicated harness or CLI peer on A2A, do not add that provider's subscription as a provider option on an open multi-provider harness peer.
- Estate-specific peer names, provider ids, and pool labels belong in the estate routing source of truth, not in this standard ([`07`](./07-repo-layout.md)).
- Changing which peer owns a pool is an explicit routing change with a recorded reason. Silent second paths are non-compliant.

## 20.2 Review checklist

- [ ] Each quota pool used on A2A has exactly one documented route.
- [ ] No open multi-provider harness peer is configured or listed for a subscription that already has a dedicated harness or CLI peer.
- [ ] Directory cards and harness provider pins match that single-route map.
