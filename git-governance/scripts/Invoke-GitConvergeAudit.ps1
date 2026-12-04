[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string]$RootPath = $(if ($env:REPOS_ROOT) { $env:REPOS_ROOT } else { Join-Path $HOME 'repos' }),
    [string]$BackupDir = (Join-Path $HOME 'git-pre-converge-backups'),
    [switch]$ApplySafeConfig,
    [switch]$CreateBundles,
    [switch]$CleanupMergedLocal
)

$ErrorActionPreference = "Stop"
$stamp = Get-Date -Format "yyyyMMdd-HHmmss"
New-Item -ItemType Directory -Path $BackupDir -Force | Out-Null
$reportPath = Join-Path $BackupDir "audit-report-$stamp.log"

function Write-Log {
    param([string]$Message)
    Write-Output $Message
    Add-Content -Path $reportPath -Value $Message
}

if ($ApplySafeConfig) {
    Write-Log "==> Applying global Git safety defaults..."
    git config --global gc.pruneExpire 90.days.ago
    git config --global gc.reflogExpire 180.days.ago
    git config --global gc.reflogExpireUnreachable 90.days.ago
    git config --global pull.ff only
    git config --global fetch.prune false
    # Keep LF safe for cross-platform Bash scripts; let .gitattributes enforce *.ps1 CRLF / *.sh LF
    git config --global core.autocrlf input
    Write-Log "    Done."
}

Write-Log "==> Scanning primary Git repositories under: $RootPath"
Write-Log "==> Report file: $reportPath"

# -Directory ensures linked worktrees (.git file) are not double-counted
$gitDirs = Get-ChildItem -Path $RootPath -Directory -Depth 4 -Force -Filter ".git" -ErrorAction SilentlyContinue

foreach ($gitDir in $gitDirs) {
    $repo = $gitDir.Parent.FullName
    $name = Split-Path $repo -Leaf
    if ($name -eq "root") {
        $name = Split-Path (Split-Path $repo -Parent) -Leaf
    }
    Write-Log ("=" * 60)
    Write-Log "REPO: $name ($repo)"

    git -C $repo rev-parse --verify HEAD 2>$null | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Write-Log "  [SKIP] Empty repository (no commits yet)."
        continue
    }

    $sym = (git -C $repo symbolic-ref refs/remotes/origin/HEAD 2>$null)
    if ($LASTEXITCODE -eq 0 -and $sym) {
        $trunk = $sym -replace '^refs/remotes/origin/', ''
    } else {
        git -C $repo show-ref --verify --quiet refs/heads/main
        if ($LASTEXITCODE -eq 0) {
            $trunk = "main"
        } else {
            git -C $repo show-ref --verify --quiet refs/heads/master
            $trunk = if ($LASTEXITCODE -eq 0) { "master" } else { (git -C $repo symbolic-ref --short HEAD 2>$null) }
        }
    }

    git -C $repo fetch --all --tags --quiet 2>$null
    if ($LASTEXITCODE -ne 0) {
        Write-Log "  [WARN] Remote fetch failed or no remote configured."
    }

    $current = (git -C $repo symbolic-ref --short HEAD 2>$null)
    if (-not $current) { $current = "DETACHED" }
    $dirty = @(git -C $repo status --porcelain).Count
    $stashes = @(git -C $repo stash list).Count
    $worktrees = @(git -C $repo worktree list)

    Write-Log "  Trunk: $trunk | Current: $current | Dirty files: $dirty | Stashes: $stashes | Worktrees: $($worktrees.Count)"
    if ($worktrees.Count -gt 1) {
        Write-Log "  Worktrees:"
        $worktrees | ForEach-Object { Write-Log "    $_" }
    }

    git -C $repo show-ref --verify --quiet "refs/remotes/origin/$trunk"
    if ($LASTEXITCODE -eq 0) {
        $counts = (git -C $repo rev-list --left-right --count "$trunk...origin/$trunk") -split "\s+"
        Write-Log "  Sync ($trunk vs origin/$trunk): ahead=$($counts[0]), behind=$($counts[1])"
        $unmergedTarget = "origin/$trunk"
    } else {
        Write-Log "  Sync: no origin/$trunk ref found."
        $unmergedTarget = $trunk
    }

    $unmerged = @(git -C $repo branch -a --no-merged $unmergedTarget)
    if ($unmerged.Count -gt 0) {
        Write-Log "  [ACTION NEEDED] Unmerged branches (vs $unmergedTarget):"
        $unmerged | ForEach-Object { Write-Log "    $_" }
    } else {
        Write-Log "  Unmerged branches: none"
    }

    $mergedLocal = @(
        git -C $repo branch --merged $trunk |
        Where-Object { $_ -notmatch '^(\*|\+)' } |
        ForEach-Object { $_.Trim() } |
        Where-Object { $_ -and $_ -notin @("master", "main") }
    )

    if ($mergedLocal.Count -gt 0) {
        Write-Log "  Safe-to-prune local branches (already merged into $trunk):"
        $mergedLocal | ForEach-Object { Write-Log "    $_" }
    }

    if ($CreateBundles) {
        $bundlePath = Join-Path $BackupDir "$name-$stamp.bundle"
        git -C $repo bundle create $bundlePath --all --quiet
        git -C $repo bundle verify $bundlePath 2>$null | Out-Null
        if ($LASTEXITCODE -eq 0) {
            Write-Log "  [BACKUP OK] Verified bundle: $bundlePath"
        } else {
            Write-Log "  [BACKUP ERROR] Bundle verification failed: $bundlePath"
        }
    }

    if ($CleanupMergedLocal) {
        foreach ($branch in $mergedLocal) {
            if ($PSCmdlet.ShouldProcess("$name/$branch", "git branch -d (safe merged delete)")) {
                git -C $repo branch -d $branch
                Write-Log "  [CLEANUP] Deleted merged local branch: $branch"
            }
        }
        if ($PSCmdlet.ShouldProcess($name, "git fetch origin --prune (remote-tracking refs only)")) {
            git -C $repo fetch origin --prune --quiet 2>$null
        }
    }
}

Write-Log "`n==> Audit complete. Log saved to $reportPath"
