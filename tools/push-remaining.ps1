# Push remaining files to GitHub in small batches with auto-retry.
# Usage: double-click push-remaining.cmd in the project root.

$ErrorActionPreference = 'Continue'
$repo = Split-Path -Parent $PSScriptRoot
if (-not (Test-Path (Join-Path $repo '.git'))) { $repo = $PSScriptRoot }
Set-Location $repo
$env:GIT_TERMINAL_PROMPT = '0'

$MaxBytes = 18MB
$MaxTries = 4
$MaxRounds = 300

function Show-Head {
    param([string]$Text)
    Write-Host ''
    Write-Host ('==== ' + $Text + ' ====')
}

Show-Head 'REPO'
Write-Host ('path: ' + $repo)

# step 1: make sure the stale proxy setting does not break the connection
& git config --global --unset http.proxy  2>$null
& git config --global --unset https.proxy 2>$null
Write-Host 'global proxy setting cleared (direct connection mode)'

$round = 0
$pushedCount = 0
$failed = $false

while ($round -lt $MaxRounds) {
    $files = @(& git ls-files --others --exclude-standard)
    if ($files.Count -eq 0) { break }

    $round++
    $batch = New-Object System.Collections.ArrayList
    $size = 0
    $lastDir = ''
    foreach ($f in $files) {
        $p = Join-Path $repo $f
        $len = 0
        if (Test-Path -LiteralPath $p) { $len = (Get-Item -LiteralPath $p).Length }
        $dir = Split-Path $f -Parent
        # keep files of the same folder together when possible
        if ($batch.Count -gt 0 -and (($size + $len) -gt $MaxBytes -or ($dir -ne $lastDir -and $size -gt ($MaxBytes * 0.6)))) { break }
        [void]$batch.Add($f)
        $size += $len
        $lastDir = $dir
    }

    $sizeMb = [math]::Round($size / 1MB, 1)
    Write-Host ('--- batch ' + $round + ' : ' + $batch.Count + ' files, ' + $sizeMb + ' MB')

    & git add -- @batch 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Write-Host 'ERROR: git add failed, stop.'
        $failed = $true
        break
    }
    & git commit -m ('add assets batch ' + $round) 2>&1 | Out-Null

    $ok = $false
    for ($i = 1; $i -le $MaxTries; $i++) {
        & git -c http.proxy= -c https.proxy= push origin main 2>&1 | Out-Null
        if ($LASTEXITCODE -eq 0) { $ok = $true; break }
        Write-Host ('    push attempt ' + $i + ' failed, retry in ' + (10 * $i) + 's ...')
        Start-Sleep -Seconds (10 * $i)
    }

    if ($ok) {
        $pushedCount++
        Write-Host '    push OK'
    } else {
        Write-Host ''
        Write-Host '!! Network is unstable. Progress is saved locally, just run this script again later.'
        $failed = $true
        break
    }
}

Show-Head 'RESULT'
Write-Host ('pushed batches: ' + $pushedCount)
$left = @(& git ls-files --others --exclude-standard)
Write-Host ('files not committed yet: ' + $left.Count)
if ($left.Count -eq 0 -and -not $failed) {
    Write-Host 'ALL DONE - everything is on GitHub now.'
}
