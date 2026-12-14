[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('Read','Queue')][string]$Mode,
    [Parameter(Mandatory)][string]$GamePath,
    [string]$Request,
    [string]$Reply,
    [string]$Queue,
    [int]$GamePid
)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'ModManager.psm1') -Force
$game = Get-DefiladePath $GamePath
$utf8 = [Text.UTF8Encoding]::new($false)
$config = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'version.json') -Raw | ConvertFrom-Json
$state = Join-Path $game '.defilade-mod-manager'
$library = Join-Path $state 'library'

function Write-Reply([string]$Path,$Result) {
    $tmp = "$Path.$([Guid]::NewGuid().ToString('N')).tmp"
    [IO.File]::WriteAllText($tmp,($Result | ConvertTo-Json -Depth 10 -Compress),$utf8)
    if ([IO.File]::Exists($Path)) {
        [IO.File]::Replace($tmp,$Path,"$tmp.bak")
        [IO.File]::Delete("$tmp.bak")
    } else { [IO.File]::Move($tmp,$Path) }
}

function Search($Task) {
    $repository = if ($Task.repository) { [string]$Task.repository } else { $config.repository }
    @(Search-DefiladeReleases $repository ([string]$Task.query))
}

function Resolve-Release($Task) {
    $match = Search $Task | Where-Object { $_.id -ceq $Task.id -and $_.version -eq $Task.version } | Select-Object -First 1
    if (-not $match) { throw 'The selected GitHub release changed. Search again before installing.' }
    $match
}

if ($Mode -eq 'Read') {
    try {
        $task = Get-Content -LiteralPath $Request -Raw -Encoding UTF8 | ConvertFrom-Json
        switch ($task.action) {
            'list' {
                $lastPath = Join-Path $state 'last-operation.json'
                $last = if ([IO.File]::Exists($lastPath)) { Get-Content -LiteralPath $lastPath -Raw -Encoding UTF8 | ConvertFrom-Json }
                $items = @()
                if ([IO.Directory]::Exists($library)) { $items = @(Get-ChildItem -LiteralPath $library -File -Filter '*.zip' | Sort-Object Name | Select-Object -ExpandProperty Name) }
                $result = @{ mods=@(Get-DefiladeMods $game | Where-Object id -ne 'defilade_manager' | Where-Object id -ne 'defilade_00_perf_bridge'); library=$items; last=$last }
            }
            'search' { $result = @(Search $task) }
            'download' { $result = Install-DefiladeRelease (Resolve-Release $task) $game -DownloadOnly }
            default { throw 'Unknown read operation.' }
        }
        Write-Reply $Reply @{ ok=$true; data=$result }
    } catch { Write-Reply $Reply @{ ok=$false; error=$_.Exception.Message } }
    return
}

if (-not [IO.Directory]::Exists($Queue)) { throw 'The operation queue is missing.' }
$guard = [IO.File]::Open((Join-Path $Queue 'worker.lock'),'OpenOrCreate','ReadWrite','None')
try {
    $running = Get-Process -Id $GamePid -ErrorAction SilentlyContinue
    if ($running -and $running.Path -eq (Join-Path $game 'Defilade.exe')) { $running.WaitForExit() }
    [void][IO.Directory]::CreateDirectory($state)
    $results = @()
    foreach ($job in Get-ChildItem -LiteralPath $Queue -File -Filter 'job-*.json' | Sort-Object Name) {
        $task = $null
        try {
            $task = Get-Content -LiteralPath $job.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
            switch ($task.action) {
                'enable' { Set-DefiladeModEnabled $game $task.id $true }
                'disable' { Set-DefiladeModEnabled $game $task.id $false }
                'remove' { [void](Remove-DefiladeMod $game $task.id) }
                'archive' { [void](Install-DefiladePackage $task.path $game -ModsOnly) }
                'library' {
                    if (-not [IO.Directory]::Exists($library)) { throw 'No offline packages were installed with the manager.' }
                    foreach ($file in Get-ChildItem -LiteralPath $library -File -Filter '*.zip' | Sort-Object Name) {
                        [void](Install-DefiladePackage $file.FullName $game -ModsOnly)
                    }
                }
                'release' {
                    if ($task.id -eq 'defilade_manager') { throw 'Run the external manager update script.' }
                    [void](Install-DefiladeRelease (Resolve-Release $task) $game)
                }
                default { throw 'Unknown queued mod operation.' }
            }
            $results += @{ ok=$true; action=$task.action; label=$task.label }
        } catch { $results += @{ ok=$false; action=$task.action; label=$task.label; error=$_.Exception.Message } }
        [IO.File]::Move($job.FullName,"$($job.FullName).done")
        Write-Reply (Join-Path $state 'last-operation.json') @{ at=[datetime]::UtcNow.ToString('o'); results=$results }
    }
} finally { $guard.Dispose() }
