# Install the skills in this repo into Claude Code, all or a selection.
#
# Usage: ./install.ps1                    pick from a menu
#        ./install.ps1 <skill>...         add these skills
#        ./install.ps1 -Remove <skill>... unlink these skills
#        ./install.ps1 -All               install every skill
#        ./install.ps1 -List              show what is installed, changing nothing
#
# A skill is a directory in this repo that contains a SKILL.md, and is installed
# as a symlink to it. A `requires:` line in its frontmatter names the skills it
# needs. Only symlinks that point into this repo are ever removed, including
# stale ones left behind by renamed or deleted skills.
#
# Without a terminal, no arguments means: refresh what is installed, or install
# everything if nothing is.
# Override the destination with CLAUDE_SKILLS_DIR (default: ~/.claude/skills).
[CmdletBinding()]
param(
    [Parameter(Position = 0, ValueFromRemainingArguments = $true)]
    [string[]]$Name,
    [switch]$All,
    [switch]$List,
    [switch]$Remove
)
$ErrorActionPreference = 'Stop'

$repo = $PSScriptRoot
$target = $env:CLAUDE_SKILLS_DIR
if (-not $target) {
    $target = Join-Path $HOME '.claude/skills'
}
$target = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($target)

$comparison = [StringComparison]::Ordinal
if ($env:OS -eq 'Windows_NT') {
    $comparison = [StringComparison]::OrdinalIgnoreCase
}
$repoPrefix = $repo + [IO.Path]::DirectorySeparatorChar

function Stop-Install([string]$message) {
    [Console]::Error.WriteLine($message)
    exit 1
}

function Get-Requirement([string]$skill) {
    $lines = @(Get-Content -LiteralPath (Join-Path (Join-Path $repo $skill) 'SKILL.md'))
    if ($lines.Count -eq 0 -or $lines[0] -ne '---') {
        return
    }
    foreach ($line in $lines[1..($lines.Count - 1)]) {
        if ($line -eq '---') {
            return
        }
        if ($line -cmatch '^requires:(.*)$') {
            return $Matches[1] -split '[,\s]+' | Where-Object { $_ }
        }
    }
}

# The skills in $among that directly require $skill.
function Get-Needer([string]$skill, $among) {
    $skills | Where-Object { $among.Contains($_) -and @(Get-Requirement $_) -contains $skill }
}

function Get-Entry([string]$entryName) {
    if (Test-Path -LiteralPath $target) {
        Get-ChildItem -LiteralPath $target -Force |
            Where-Object { $_.Name.Equals($entryName, $comparison) }
    }
}

# Where a symlink or junction points, or $null for anything else.
function Get-LinkDestination($entry) {
    if ($entry.LinkType -notin 'SymbolicLink', 'Junction') {
        return $null
    }
    $destination = [string]($entry.Target | Select-Object -First 1)
    if (-not $destination) {
        return $null
    }
    if (-not [IO.Path]::IsPathRooted($destination)) {
        $destination = [IO.Path]::Combine($target, $destination)
    }
    return [IO.Path]::GetFullPath($destination).TrimEnd([IO.Path]::DirectorySeparatorChar)
}

function Test-IntoRepo($entry) {
    $destination = Get-LinkDestination $entry
    return [bool]($destination -and
        ($destination.Equals($repo, $comparison) -or $destination.StartsWith($repoPrefix, $comparison)))
}

# none, ok, stale (ours, but pointing at the wrong place) or blocked (not ours).
function Get-State([string]$skill) {
    $entry = Get-Entry $skill
    if (-not $entry) {
        return 'none'
    }
    if (-not (Test-IntoRepo $entry)) {
        return 'blocked'
    }
    if ((Get-LinkDestination $entry).Equals((Join-Path $repo $skill), $comparison)) {
        return 'ok'
    }
    return 'stale'
}

function Remove-Link($entry) {
    if ($entry.Attributes -band [IO.FileAttributes]::Directory) {
        [IO.Directory]::Delete($entry.FullName)
    } else {
        [IO.File]::Delete($entry.FullName)
    }
}

# Add to $desired everything its skills require.
function Add-Requirement {
    $noted = @{}
    do {
        $changed = $false
        foreach ($skill in @($skills | Where-Object { $desired.Contains($_) })) {
            foreach ($dep in Get-Requirement $skill) {
                if ($skills -cnotcontains $dep) {
                    Stop-Install "$skill requires unknown skill $dep"
                }
                if ($desired.Contains($dep)) {
                    continue
                }
                if ((Get-State $dep) -eq 'blocked') {
                    if (-not $noted[$dep]) {
                        Write-Host "note: $skill needs $dep; leaving what is already at $(Join-Path $target $dep)"
                    }
                    $noted[$dep] = $true
                    continue
                }
                Write-Host "adding ${dep}: $skill needs it"
                [void]$desired.Add($dep)
                $changed = $true
            }
        }
    } while ($changed)
}

function Show-Skill([switch]$Numbered) {
    $number = 0
    foreach ($skill in $skills) {
        $number++
        $mark = '[ ]'
        $note = ''
        $deps = @(Get-Requirement $skill)
        if ($deps.Count) {
            $note = 'needs ' + ($deps -join ', ')
        }
        if ($desired.Contains($skill)) {
            $mark = '[x]'
        }
        if ((Get-State $skill) -eq 'blocked') {
            $mark = ' - '
            $note = 'blocked: something not from this repo is already there'
        }
        $prefix = '  '
        if ($Numbered) {
            $prefix = '  {0,2} ' -f $number
        }
        Write-Host ('{0}{1} {2,-20} {3}' -f $prefix, $mark, $skill, $note).TrimEnd()
    }
}

# Apply one line of menu input to $desired.
function Switch-Skill([string]$line) {
    $before = @($desired)
    $picked = @()
    foreach ($token in $line -split '[,\s]+' | Where-Object { $_ }) {
        if ($token -ceq 'a' -or $token -ceq 'n') {
            $desired.Clear()
            if ($token -ceq 'a') {
                foreach ($skill in $skills) {
                    if ((Get-State $skill) -ne 'blocked') {
                        [void]$desired.Add($skill)
                    }
                }
            }
            $picked = @()
            continue
        }
        $problem = $null
        if ($token -notmatch '^([0-9]{1,4})(?:-([0-9]{1,4}))?$') {
            $problem = "not understood: $token"
        } else {
            $first = [int]$Matches[1]
            $last = $first
            if ($Matches[2]) {
                $last = [int]$Matches[2]
            }
            if ($first -lt 1 -or $last -gt $skills.Count -or $first -gt $last) {
                $problem = "out of range: $token"
            }
        }
        if ($problem) {
            Write-Host $problem
            $desired.Clear()
            foreach ($skill in $before) {
                [void]$desired.Add($skill)
            }
            return
        }
        $picked += $skills[($first - 1)..($last - 1)]
    }

    foreach ($skill in $picked) {
        if ((Get-State $skill) -eq 'blocked') {
            Write-Host "cannot select ${skill}: $(Join-Path $target $skill) is not from this repo"
        } elseif (-not $desired.Remove($skill)) {
            [void]$desired.Add($skill)
        }
    }

    foreach ($skill in $before) {
        if ($desired.Contains($skill)) {
            continue
        }
        $by = @(Get-Needer $skill $desired)
        if ($by.Count) {
            Write-Host "keeping ${skill}: needed by $($by -join ', ')"
            [void]$desired.Add($skill)
        }
    }
    Add-Requirement
}

$names = @($Name | Where-Object { $_ } | ForEach-Object { $_.TrimEnd('/', '\') })
$usage = 'usage: install.ps1 [-All | -List | -Remove <skill>... | <skill>...]'
if (([int]$All.IsPresent + [int]$List.IsPresent + [int]$Remove.IsPresent) -gt 1 -or
    (($All -or $List) -and $names.Count) -or
    ($Remove -and -not $names.Count)) {
    Stop-Install $usage
}

$skills = @(Get-ChildItem -LiteralPath $repo -Directory |
    Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'SKILL.md') -PathType Leaf } |
    ForEach-Object { $_.Name } |
    Sort-Object)
foreach ($requested in $names) {
    if ($skills -cnotcontains $requested) {
        Stop-Install "unknown skill: $requested (available: $($skills -join ' '))"
    }
}

$installed = @($skills | Where-Object { (Get-State $_) -in 'ok', 'stale' })
$available = @($skills | Where-Object { (Get-State $_) -ne 'blocked' })

$anyLink = $false
if (Test-Path -LiteralPath $target) {
    $anyLink = [bool](Get-ChildItem -LiteralPath $target -Force | Where-Object { Test-IntoRepo $_ })
}

$desired = New-Object 'System.Collections.Generic.HashSet[string]'
foreach ($skill in $installed) {
    [void]$desired.Add($skill)
}

if ($List) {
    Write-Host "Skills -> $target"
    Write-Host ''
    Show-Skill
    exit 0
} elseif ($All) {
    foreach ($skill in $skills) {
        if ($available -ccontains $skill) {
            [void]$desired.Add($skill)
        } else {
            [Console]::Error.WriteLine("skipped ${skill}: $(Join-Path $target $skill) already exists and is not from this repo")
        }
    }
} elseif ($Remove) {
    foreach ($requested in $names) {
        [void]$desired.Remove($requested)
    }
    foreach ($requested in $names) {
        if ($installed -cnotcontains $requested) {
            Write-Host "$requested is not installed from this repo"
            continue
        }
        $by = @(Get-Needer $requested $desired)
        if ($by.Count) {
            Stop-Install "cannot remove ${requested}: needed by $($by -join ', '). Nothing changed."
        }
    }
} elseif ($names.Count) {
    foreach ($requested in $names) {
        if ($available -ccontains $requested) {
            [void]$desired.Add($requested)
        } else {
            [Console]::Error.WriteLine("skipped ${requested}: $(Join-Path $target $requested) already exists and is not from this repo")
        }
    }
} else {
    if (-not $anyLink) {
        foreach ($skill in $available) {
            [void]$desired.Add($skill)
        }
    }
    if (-not [Console]::IsInputRedirected) {
        Add-Requirement
        Write-Host "Skills -> $target"
        while ($true) {
            Write-Host ''
            Show-Skill -Numbered
            Write-Host ''
            Write-Host 'Toggle by number or range (3 7-8), a = all, n = none,'
            Write-Host 'Enter = apply, q = quit without changes'
            Write-Host -NoNewline '> '
            $line = [Console]::ReadLine()
            if ($null -eq $line -or $line.Trim() -ceq 'q') {
                Write-Host 'nothing changed'
                exit 0
            }
            if (-not $line.Trim()) {
                break
            }
            Switch-Skill $line
        }
    }
}
Add-Requirement

[void][IO.Directory]::CreateDirectory($target)

foreach ($link in Get-ChildItem -LiteralPath $target -Force) {
    if ((Test-IntoRepo $link) -and -not ($skills | Where-Object {
                $_.Equals($link.Name, $comparison) -and $desired.Contains($_) })) {
        Remove-Link $link
        Write-Output "unlinked $($link.Name)"
    }
}

$count = 0
foreach ($skill in $skills) {
    if (-not $desired.Contains($skill)) {
        continue
    }
    $state = Get-State $skill
    if ($state -eq 'blocked') {
        continue
    }
    $linkPath = Join-Path $target $skill
    if ($state -ne 'ok') {
        if ($state -eq 'stale') {
            Remove-Link (Get-Entry $skill)
        }
        # Symlinks need admin or Developer Mode; a junction does not, and works for a directory.
        try {
            New-Item -ItemType SymbolicLink -Path $linkPath -Target (Join-Path $repo $skill) -ErrorAction Stop | Out-Null
        } catch {
            New-Item -ItemType Junction -Path $linkPath -Target (Join-Path $repo $skill) | Out-Null
        }
        if ($state -eq 'stale') {
            Write-Output "relinked $skill"
        } else {
            Write-Output "linked $skill"
        }
    }
    $count++
}
Write-Output "$count installed"
