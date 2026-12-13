# Usage: review.ps1 <id> <title> <base> <head> <intent> [repo]
# Requires MANAGER_DIR and HC_TERMINAL_ID. GPT_EFFORT defaults to medium.
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false

if (-not $env:MANAGER_DIR) {
    [Console]::Error.WriteLine('set MANAGER_DIR to the manager scratchpad')
    exit 1
}
if (-not $env:HC_TERMINAL_ID) {
    [Console]::Error.WriteLine('not running inside Herdr')
    exit 1
}
if ($args.Count -lt 5) {
    [Console]::Error.WriteLine('usage: review.ps1 <id> <title> <base> <head> <intent> [repo]')
    exit 64
}
$id, $title, $base, $head, $intent = $args[0..4]
$repo = $args[5]
if (-not $repo) {
    $repo = (Get-Location).Path
}
$effort = $env:GPT_EFFORT
if (-not $effort) {
    $effort = 'medium'
}

foreach ($revision in @('base', 'head')) {
    $ref = Get-Variable -Name $revision -ValueOnly
    git -C $repo rev-parse --verify -q --end-of-options "${ref}^{commit}" | Out-Null
    if ($LASTEXITCODE -ne 0) {
        [Console]::Error.WriteLine("unknown $revision $ref in $repo")
        exit 1
    }
}
$base = git -C $repo merge-base -- $base $head
if ($LASTEXITCODE -ne 0) {
    exit 1
}

$template = Join-Path (Split-Path -Parent $PSScriptRoot) 'templates/review-brief.md'
$brief = [IO.File]::ReadAllText($template)
$values = [ordered]@{
    TITLE = $title
    BASE = $base
    HEAD = $head
    INTENT = $intent
    REPO = $repo
    OUTPUT = 'Give your whole review as your final answer, as a list. Your sandbox is read-only: do not write files and do not reply through hc.'
}
foreach ($key in $values.Keys) {
    $brief = $brief.Replace("{{$key}}", [string]$values[$key])
}
$briefPath = Join-Path $env:MANAGER_DIR "$id-brief-gpt.md"
$briefPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($briefPath)
[IO.File]::WriteAllText($briefPath, $brief)
if (-not $brief.Length) {
    [Console]::Error.WriteLine("empty brief $briefPath")
    exit 1
}

$catalog = codex debug models
if ($LASTEXITCODE -ne 0) {
    exit 1
}
$model = ($catalog -join "`n" | ConvertFrom-Json).models |
    Where-Object { $_.slug -ceq 'gpt-6-luna' } | Select-Object -First 1
$supported = $model.supported_reasoning_levels.effort
if ($supported -cnotcontains $effort) {
    [Console]::Error.WriteLine("gpt-6-luna with effort $effort is not in the Codex catalog ($supported); GPT review not started")
    exit 1
}

$terminal = "gpt-$id"
function Start-ReviewCodex {
    # Herdr can return a nonzero exit code when the old terminal is absent.
    $ErrorActionPreference = 'Continue'
    hc kill $terminal 2>$null | Out-Null
    hc rm $terminal 2>$null | Out-Null
    hc run --bg --json --name $terminal --cwd $repo codex --no-alt-screen -m gpt-6-luna -c "model_reasoning_effort=$effort" -c check_for_update_on_startup=false -s read-only -a never | Out-Null
    if ($LASTEXITCODE -ne 0) {
        return $false
    }
    hc wait $terminal --timeout 60 | Out-Null
    $terminalJson = hc get $terminal --json
    if ($LASTEXITCODE -ne 0) {
        return $false
    }
    try {
        $session = $terminalJson -join "`n" | ConvertFrom-Json
    } catch {
        return $false
    }
    $status = $session.status
    if ($status -isnot [string]) {
        $status = $status.state
    }
    return ($session.state -ceq 'live' -and $status -ceq 'idle')
}

if (-not (Start-ReviewCodex) -and -not (Start-ReviewCodex)) {
    [Console]::Error.WriteLine("Codex did not start in ${terminal}; hc read $terminal")
    exit 1
}
hc send $terminal ($brief.TrimEnd("`n")) | Out-Null
if ($LASTEXITCODE -ne 0) {
    exit 1
}
# Codex can swallow the Enter that follows a long paste, leaving the brief unsent: press it again.
Start-Sleep -Seconds 3
if (((hc get $terminal --json) -join "`n" | ConvertFrom-Json).turn -eq 0) {
    hc keys $terminal enter | Out-Null
}
Write-Output "gpt: $terminal ($effort)"
