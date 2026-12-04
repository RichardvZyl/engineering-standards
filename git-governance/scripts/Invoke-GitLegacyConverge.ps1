[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string]$RootPath = $(if ($env:REPOS_ROOT) { $env:REPOS_ROOT } else { Join-Path $HOME 'repos' }),
    [string]$RepoPath = "",
    [string]$Only = "",
    [ValidateSet("Audit", "Rescue", "ArchiveWip", "PruneMerged")]
    [string]$Mode = "Audit",
    [string]$ArchivePattern = '^(wip-|.*-dirty-.*|rescue/)',
    [switch]$DeleteRemote,
    [switch]$NoPush,
    [switch]$Apply,
    [string]$LogDir = (Join-Path $HOME "git-pre-converge-backups")
)

$ErrorActionPreference = "Stop"
$stamp = Get-Date -Format "yyyyMMdd-HHmmss"
New-Item -ItemType Directory -Path $LogDir -Force | Out-Null
$logFile = Join-Path $LogDir "legacy-converge-$($Mode.ToLower())-$stamp.log"

function Write-Log {
    param([string]$Message)
    Write-Output $Message
    Add-Content -Path $logFile -Value $Message
}

function ConvertTo-SafeSlug {
    param([string]$Text)
    return (($Text.ToLower() -replace '[^a-z0-9._-]+', '-') -replace '^-+|-+$', '')
}

function Get-ResolvedRepoName {
    param([string]$Repo)
    $leaf = Split-Path $Repo -Leaf
    if ($leaf -eq "root") {
        return (Split-Path (Split-Path $Repo -Parent) -Leaf)
    }
    return $leaf
}

function Get-RepoTrunk {
    param([string]$Repo)
    $originHead = (git -C $Repo symbolic-ref --quiet refs/remotes/origin/HEAD 2>$null)
    if ($LASTEXITCODE -eq 0 -and $originHead) {
        return ($originHead -replace '^refs/remotes/origin/', '')
    }
    git -C $Repo show-ref --verify --quiet refs/heads/main
    if ($LASTEXITCODE -eq 0) { return "main" }
    git -C $Repo show-ref --verify --quiet refs/heads/master
    if ($LASTEXITCODE -eq 0) { return "master" }
    return (git -C $Repo symbolic-ref --short HEAD 2>$null)
}

function Get-RepoWorktrees {
    param([string]$Repo)
    return @(
        git -C $Repo worktree list --porcelain |
        Where-Object { $_ -like "worktree *" } |
        ForEach-Object { $_.Substring(9) }
    )
}

$repos = @()
if ($RepoPath) {
    if (-not (Test-Path (Join-Path $RepoPath ".git") -PathType Container)) {
        throw "Primary Git clone required at $RepoPath"
    }
    $repos += (Resolve-Path $RepoPath).Path
} else {
    $gitDirs = Get-ChildItem -Path $RootPath -Directory -Depth 4 -Force -Filter ".git" -ErrorAction SilentlyContinue
    foreach ($gd in $gitDirs) {
        $rp = $gd.Parent.FullName
        $rn = Get-ResolvedRepoName -Repo $rp
        if ($Only -and ($rn -notmatch $Only)) { continue }
        $repos += $rp
    }
}

$modeLabel = if ($Apply) { "APPLY" } else { "DRY-RUN" }
Write-Log "==> Mode: $Mode | Action: $modeLabel | Repos: $($repos.Count)"
Write-Log "==> Log: $logFile"

foreach ($repo in $repos) {
    $name = Get-ResolvedRepoName -Repo $repo
    Write-Log ("=" * 60)
    Write-Log "REPO: $name ($repo)"

    git -C $repo rev-parse --verify HEAD 2>$null | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Write-Log "  [SKIP] Empty repository (no commits yet)."
        continue
    }

    git -C $repo fetch --all --tags --quiet 2>$null
    if ($LASTEXITCODE -ne 0) {
        Write-Log "  [WARN] Remote fetch failed or no remote configured."
    }

    $trunk = Get-RepoTrunk -Repo $repo
    git -C $repo show-ref --verify --quiet "refs/remotes/origin/$trunk"
    $target = if ($LASTEXITCODE -eq 0) { "origin/$trunk" } else { $trunk }
    Write-Log "  Default trunk: $trunk | Comparison target: $target"

    $hasOrigin = $true
    git -C $repo remote get-url origin 2>$null | Out-Null
    if ($LASTEXITCODE -ne 0) { $hasOrigin = $false }

    switch ($Mode) {
        "Audit" {
            Write-Log "  Worktrees:"
            foreach ($wt in (Get-RepoWorktrees -Repo $repo)) {
                $wb = (git -C $wt symbolic-ref --short HEAD 2>$null)
                if (-not $wb) { $wb = "DETACHED" }
                $dirty = @(git -C $wt status --porcelain).Count
                Write-Log "    - $wt [branch=$wb, dirty=$dirty]"
            }
            $stashes = @(git -C $repo stash list)
            Write-Log "  Stashes: $($stashes.Count)"
            $stashes | ForEach-Object { Write-Log "    $_" }

            Write-Log "  Unmerged branches (vs $target):"
            $refs = @(git -C $repo for-each-ref --format="%(refname:short)" --no-merged=$target refs/heads refs/remotes/origin) |
                Where-Object { $_ -and $_ -notin @("origin", "origin/HEAD", $trunk, "origin/$trunk") }
            if ($refs.Count -eq 0) {
                Write-Log "    none"
            } else {
                foreach ($ref in $refs) {
                    $shortName = $ref -replace '^origin/', ''
                    $label = if ($shortName -match $ArchivePattern) { "ARCHIVE-CANDIDATE" } else { "REVIEW-FOR-MERGE" }
                    $cnt = (git -C $repo rev-list --count "$target..$ref" 2>$null)
                    Write-Log "    [$label] $ref ($cnt commits ahead of $target)"
                    @(git -C $repo log --oneline -n 10 "$target..$ref") | ForEach-Object { Write-Log "      $_" }
                    @(git -C $repo diff --stat "$target...$ref" | Select-Object -Last 12) | ForEach-Object { Write-Log "      $_" }
                }
            }
        }

        "Rescue" {
            foreach ($wt in (Get-RepoWorktrees -Repo $repo)) {
                $dirty = @(git -C $wt status --porcelain).Count
                if ($dirty -eq 0) { continue }
                if ((Split-Path $wt -Leaf) -eq 'root') {
                    Write-Log "  [WARN-ROOT-DIRTY] Base checkout '$wt' has $dirty dirty entries; skipping checkout inside root/ per Standard 10."
                    continue
                }
                $slug = ConvertTo-SafeSlug -Text (Split-Path $wt -Leaf)
                $rescueBranch = "rescue/$slug-$stamp"
                if (-not $Apply) {
                    Write-Log "  [DRY-RUN] Dirty worktree ($dirty entries): $wt -> would commit to '$rescueBranch'"
                } elseif ($PSCmdlet.ShouldProcess($wt, "Commit $dirty dirty entries to $rescueBranch")) {
                    Write-Log "  [RESCUE] Committing $dirty dirty entries in '$wt' to '$rescueBranch'"
                    git -C $wt checkout -b $rescueBranch
                    git -C $wt add -A
                    git -C $wt commit -m "wip: rescue dirty working tree ($slug) before convergence"
                    if (-not $NoPush -and $hasOrigin) {
                        git -C $wt push -u origin $rescueBranch
                    }
                }
            }

            $stashes = @(git -C $repo stash list)
            for ($idx = 0; $idx -lt $stashes.Count; $idx++) {
                $stashBranch = "rescue/stash-$idx-$stamp"
                $stashSha = (git -C $repo rev-parse "stash@{$idx}")
                if (-not $Apply) {
                    Write-Log "  [DRY-RUN] Stash stash@{$idx} ($stashSha) -> would branch '$stashBranch'"
                } elseif ($PSCmdlet.ShouldProcess("$name/stash@{$idx}", "Create durable branch $stashBranch")) {
                    Write-Log "  [RESCUE] Creating durable branch '$stashBranch' from stash@{$idx} ($stashSha)"
                    git -C $repo branch $stashBranch $stashSha
                    if (-not $NoPush -and $hasOrigin) {
                        git -C $repo push origin $stashBranch
                    }
                }
            }
        }

        "ArchiveWip" {
            $refs = @(git -C $repo for-each-ref --format="%(refname:short)" --no-merged=$target refs/heads refs/remotes/origin) |
                Where-Object { $_ -and $_ -notin @("origin", "origin/HEAD", $trunk, "origin/$trunk") }
            $count = 0
            foreach ($ref in $refs) {
                $shortName = $ref -replace '^origin/', ''
                if ($shortName -notmatch $ArchivePattern) { continue }
                $sha = (git -C $repo rev-parse $ref)
                $existing = @(git -C $repo tag --list 'archive/*' --contains $sha)
                if ($existing.Count -gt 0) {
                    Write-Log "  [ALREADY-ARCHIVED] $ref ($sha) covered by '$($existing[0])'"
                    continue
                }
                $tagName = "archive/$(ConvertTo-SafeSlug -Text $shortName)-$stamp"
                if (-not $Apply) {
                    Write-Log "  [DRY-RUN] Would tag $ref ($sha) as '$tagName'"
                    $count++
                } elseif ($PSCmdlet.ShouldProcess("$name/$ref", "Create and push archive tag $tagName")) {
                    Write-Log "  [ARCHIVE] Tagging $ref ($sha) as '$tagName'"
                    git -C $repo tag $tagName $sha
                    if (-not $NoPush -and $hasOrigin) {
                        git -C $repo push origin $tagName
                    }
                    $count++
                }
            }
            if ($count -eq 0) {
                Write-Log "  No new WIP/dirty branches matched archive pattern '$ArchivePattern'."
            }
        }

        "PruneMerged" {
            $mergedLocal = @(
                git -C $repo branch --merged $target |
                Where-Object { $_ -notmatch '^(\*|\+)' } |
                ForEach-Object { $_.Trim() } |
                Where-Object { $_ -and $_ -notin @("master", "main", "fully-merged", $trunk) }
            )
            if ($mergedLocal.Count -eq 0) {
                Write-Log "  Merged local branches to delete: none"
            } else {
                foreach ($b in $mergedLocal) {
                    if (-not $Apply) {
                        Write-Log "  [DRY-RUN] Would safe-delete merged local branch: git branch -d $b"
                    } elseif ($PSCmdlet.ShouldProcess("$name/$b", "git branch -d")) {
                        Write-Log "  [PRUNE-LOCAL] git branch -d $b"
                        git -C $repo branch -d $b
                    }
                }
            }

            if ($DeleteRemote -and $hasOrigin) {
                $mergedRemote = @(
                    git -C $repo branch -r --merged "origin/$trunk" |
                    Where-Object { $_ -notmatch '->' } |
                    ForEach-Object { $_.Trim() } |
                    Where-Object { $_ -like "origin/*" } |
                    ForEach-Object { $_ -replace '^origin/', '' } |
                    Where-Object { $_ -and $_ -notin @("HEAD", "master", "main", "fully-merged", $trunk) }
                )
                if ($mergedRemote.Count -eq 0) {
                    Write-Log "  Merged remote branches to delete: none"
                } else {
                    foreach ($rb in $mergedRemote) {
                        if (-not $Apply) {
                            Write-Log "  [DRY-RUN] Would delete merged remote branch: git push origin --delete $rb"
                        } elseif ($PSCmdlet.ShouldProcess("$name/origin/$rb", "git push origin --delete")) {
                            Write-Log "  [PRUNE-REMOTE] git push origin --delete $rb"
                            git -C $repo push origin --delete $rb
                        }
                    }
                }
            }

            if (-not $Apply) {
                Write-Log "  [DRY-RUN] Would run: git fetch origin --prune (remote-tracking pointers only; object store untouched)"
            } elseif ($PSCmdlet.ShouldProcess($name, "git fetch origin --prune")) {
                Write-Log "  [PRUNE-REFS] git fetch origin --prune (object store untouched)"
                git -C $repo fetch origin --prune --quiet 2>$null
            }
        }
    }
}

Write-Log "`n==> Completed mode '$Mode'. Review $logFile."
