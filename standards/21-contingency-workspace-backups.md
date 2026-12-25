<!-- ─────────────────────────────────────────────────────────────────────────────
     VENDORED — READ-ONLY IN THIS REPOSITORY.
     This file is synced from the upstream engineering-standards repository.
     Local edits are overwritten by the next standards-sync pull request.
     Disagree with a rule? Change it upstream and let the sync carry it everywhere.
     ───────────────────────────────────────────────────────────────────────────── -->

# 21 — Contingency backups before workspace changes

- **Status:** Draft

Use versioned OS file backups and local Git checkpoints together. File history can recover files outside Git and survive the loss of the workspace drive. Git gives tracked files a precise, reviewable recovery point immediately before a change.

## Configure file history

- Enable the operating system's versioned file backup, such as Windows File History, or an equivalent managed backup. Store the backup on a separate physical drive or approved independent backup storage. A second partition on the workspace drive shares its failure risk.
- Verify that the backup includes the actual workspace and any approved untracked files you need to recover. A workspace outside the default backup folders may need explicit inclusion. Follow the team's rules for access, encryption, and retention.
- Confirm a recent backup exists and periodically restore a representative file to a separate location. Verify its contents before relying on the backup.

## Create a Git recovery point

- Before editing, review the intended paths and any pending changes. A clean Git tree already has a checkpoint at the current commit. For uncommitted work that belongs in Git, stage only the intended paths, inspect the staged diff, and commit locally on an allowed branch before editing.
- Keep credentials, private data, generated files, and unrelated work out of the checkpoint. Use the approved backup for files outside Git. Respect branch protections and worktree conventions.
- Use the checkpoint and file history in place of ad hoc .bak copies. For recovery, inspect the prior revision or restore a backup to a separate location before applying the needed files. Preserve current work while recovering.
