# 0003 — Storage tiers by drive type

- **Status:** Accepted
- **Date:** 2026-12-05
- **Cost to reverse:** Costly — every host that has placed logs, service bundles, or
  harness checkouts by the old convention must be re-laid-out, publishers re-pointed,
  and agents re-taught which tier each path resolves to; bounded and plannable, but not
  a single revert once volumes are in use

## Context

Standard 18's publish-only path (§18.6) permits build output anywhere a configured
deploy/runtime root allows. That latitude left two failure modes open on a host with
mixed media. Append-heavy logs land by default beside the services that emit them, so
unbounded log growth sits on, and wears, fast solid-state media for no read benefit.
And without a stated tiering rule, harness checkouts and interactive working files —
including the checkouts mounted for isolated workers — accumulate on the same primary
solid-state volume as the hot-path background services, contending for the fastest
media with files that are cold by comparison.

The prior informal guidance placed data/logs under the service tree. Once the log
volume grows, every service move carries the logs with it, and every log rotation
risks the service volume. The forced decision: state placement by drive type so the
tiers survive any concrete volume layout, and supersede the service-tree data/logs
guidance for good.

Estate mapping (instance, recorded here so the convention stays generic): the primary
solid-state volume holds only the most active background services; the harness and
interactive tier holds the checkouts used for isolated workers; logs hold only on
rotational media.

## Options considered

| Option | Upside | Downside | Cost to reverse |
|---|---|---|---|
| Status quo — data/logs under the service tree (do nothing) | No layout work; publishers stay as-is | Unbounded logs share and wear the service volume; moves carry logs; tiering is implicit and per-host | Reversible — none beyond leaving the hazard in place |
| Storage tiers by drive type *(chosen)* — logs on rotational media only, hot-path service bundles on the primary solid-state volume only, harnesses and interactive files on their own tier | Log growth is isolated from service volumes; fast media is reserved for the hot path; tiers are stated by type so any host layout can resolve them | One-time re-layout of existing hosts; publishers and runbooks must resolve configured roots per tier; agents must learn the tier rule | Costly — re-lay-out volumes and re-point publishers across hosts |
| Logs and harnesses on the primary solid-state volume, services elsewhere | Fast log reads | Wastes the fastest media on append-heavy writes and cold files; hot-path services contend with everything else | Costly — same re-layout in the wrong direction |

**The chosen row's rating is the one in the header.** If the two disagree, the record is wrong in
one of them and a reader cannot tell which.

## Decision

Placement is stated by **drive type**, never by drive letter. Logs live on rotational
media (HDD) only and are never placed on any solid-state drive. Only the runnable
release bundles of the most active background services live on the primary
solid-state volume. Harness checkouts — including checkouts mounted for isolated
workers — interactive repos, and other working files live on their own tier, off the
hot path and off the log volume. A configured deploy/runtime/log root resolves each
tier to a concrete location at use time. This supersedes Standard 18's prior
guidance placing data/logs under the service tree. The convention is recorded as
standard [`18.7`](../../standards/18-deploy-artifacts-are-not-source.md#187-storage-tiers-by-drive-type).

What settled it: logs are the only tier whose growth is unbounded, so they are the
tier that must be isolated first; and fast media reserved for the hot path stays fast
only when everything cold is given somewhere else to live.

## Consequences

- Hosts that today co-locate logs with services need a one-time move of log roots to
  rotational media and a re-point of publishers and rotation config.
- Harness and interactive checkouts move off the primary solid-state volume; isolated
  worker mounts resolve to the harness tier, never to the service or log volume.
- Publishers gain a per-tier root to resolve (deploy/runtime/log); runbooks name the
  tier, not the concrete volume.
- Health/status surfaces that report build identity are unaffected, but operators gain
  a cheap check: a service bundle or log path on the wrong tier is a placement error
  of the same class as a `.git` directory under the deploy root.
- Unwelcome but accepted: mixed-media hosts carry three tiers to administer instead
  of one tree, and single-media hosts must still observe the separation logically via
  distinct configured roots (satisfying §18.8's single-media provision) so the layout
  survives the next hardware change.
