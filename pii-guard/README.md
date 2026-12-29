# PII & Secret Guard Kit (Standard 19.7 Companion Tooling)

Reusable, fail-closed PII and secret guard templates for open-source downstream pairs (`public-<component>` + `private-<component>`) governed by **Standard 19.7** (*Open-source upstreams and private downstreams*).

## Included files

| File | Install Target | Purpose |
| :--- | :--- | :--- |
| `scripts/content-guard.py` | `scripts/content-guard.py` | Fail-closed scanner for tracked files, `--git-range` commit diffs, and PDF blobs. Redacts all matched text in logs. |
| `githooks/pre-push` | `.githooks/pre-push` | Blocks committing/pushing `.content-guard-patterns.json` and runs local `content-guard.py` before any push. |
| `workflows/pii-and-secret-gate.yml` | `.github/workflows/pii-and-secret-gate.yml` | Hydrates `.content-guard-patterns.json` from `secrets.CONTENT_GUARD_PATTERNS`, runs `content-guard.py` + `gitleaks`, shreds the dictionary in `if: always()`. Install on **both** `private-<component>` (private-draft-first promotion gate) and `public-<component>` (public re-scan gate). |
| `workflows/keep-private.yml` | `.github/workflows/keep-private.yml` | Install on `private-<component>`: reverts accidental public visibility via `secrets.VISIBILITY_GUARD_TOKEN` and opens a security alert issue. |
| `workflows/sync-public-to-private.yml` | `.github/workflows/sync-public-to-private.yml` | Install on `public-<component>`: pushes upstream-synced commits to a sync branch on `private-<component>` and opens/updates a draft PR. |
| `gitignore.snippet` | Append to `.gitignore` | Excludes `.content-guard-patterns.json`, `*.private.md`, and `.env*` from git. |

## Strict rule: never commit `.content-guard-patterns.json`

This kit deliberately **excludes** `.content-guard-patterns.json`. Keep exact personal identifiers, account/reference numbers, hostnames, paths, and client names strictly outside public history:

1. Locally: keep `.content-guard-patterns.json` gitignored and enable `git config core.hooksPath .githooks`.
2. In CI: store the JSON dictionary in the `CONTENT_GUARD_PATTERNS` repository secret. The workflow hydrates it at runtime and shreds it in `if: always()`.
3. Outward promotion: run the gate on a **private draft PR** in `private-<component>` first and obtain explicit owner approval on the exact candidate SHA before any write to `public-<component>`, then re-scan on `public-<component>` before marking ready or opening upstream.
