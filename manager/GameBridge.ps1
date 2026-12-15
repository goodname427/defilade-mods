[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('Read')][string]$Mode,
    [Parameter(Mandatory)][string]$GamePath,
    [string]$Request,
    [string]$Reply,
    [int]$GamePid
)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'ModManager.psm1') -Force
$game = Get-DefiladePath $GamePath
$utf8 = [Text.UTF8Encoding]::new($false)
$config = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'version.json') -Raw -Encoding UTF8 | ConvertFrom-Json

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
    @(Search-DefiladeReleases $repository ([string]$Task.query) -History)
}

function Apply-Selection($Task) {
    $before = @{}
    foreach ($record in Get-DefiladeMods $game) { $before[$record.id] = $record }
    $runtime = $null
    if ($GamePid -and $Task.game_app_id -in 5246700,5592220) {
        $runtime = @{game_version=$Task.game_version; game_app_id=$Task.game_app_id}
    }
    if ($Task.action -in 'archive','release') {
        $results = @(Install-DefiladeBatch $game $Task.assets $Task.paths $GamePid "$Reply.progress.json" -Runtime $runtime)
    } else {
        # Enabling visits prerequisites first when both are selected.
        $remaining = [Collections.Generic.List[string]]::new()
        foreach ($id in $Task.ids | Select-Object -Unique) {
            if ($id -in 'defilade_manager','defilade_00_perf_bridge' -or -not $before.ContainsKey($id)) { throw "Invalid mod selection: $id" }
            $remaining.Add($id)
        }
        $results = while ($remaining.Count) {
            $id = if ($Task.action -eq 'enable') {
                $remaining | Where-Object { -not @($before[$_].requires | Where-Object { $_ -and $remaining.Contains($_) }).Count } | Select-Object -First 1
            } else { $remaining[0] }
            if (-not $id) { throw 'The selected mods have circular dependencies.' }
            [void]$remaining.Remove($id)
            try {
                switch ($Task.action) {
                    'enable' { Set-DefiladeModEnabled $game $id $true $GamePid -Runtime $runtime }
                    'disable' { Set-DefiladeModEnabled $game $id $false $GamePid }
                    'remove' { [void](Remove-DefiladeMod $game $id $GamePid) }
                }
                @{ ok=$true; id=$id }
            } catch { @{ ok=$false; id=$id; error=$_.Exception.Message } }
        }
    }
    $after = @{}
    foreach ($record in Get-DefiladeMods $game) { $after[$record.id] = $record }
    foreach ($result in $results) {
        $result.before = $before[$result.id]
        $result.after = $after[$result.id]
    }
    @{ results=@($results | Where-Object { $_ }); action=$Task.action }
}

try {
    $task = Get-Content -LiteralPath $Request -Raw -Encoding UTF8 | ConvertFrom-Json
    $result = switch ($task.action) {
        'build' { @{ hash=(Get-GameBuild $game); migration=(Get-LocalMigrationRules) } }
        'list' { @{ mods=@(Get-DefiladeMods $game | Where-Object id -notin 'defilade_manager','defilade_00_perf_bridge') } }
        'search' { ,@(Search $task) }
        'info' { Get-DefiladeReleaseInfo $task.asset }
        'download' {
            $count = @($task.assets).Count
            $index = 0
            ,@(foreach ($asset in $task.assets) {
                $index++
                $title = if ($asset.title) { $asset.title } else { $asset.id }
                $progress = @{ path="$Reply.progress.json"; index=$index; count=$count; title=$title; size=$asset.size }
                try { @{ id=$asset.id; ok=$true; path=(Install-DefiladeRelease $asset $game -DownloadOnly -Progress $progress) } }
                catch { @{ id=$asset.id; ok=$false; error=$_.Exception.Message } }
            })
        }
        { $_ -in 'enable','disable','remove','archive','release','update-manager' } {
            if ($GamePid) {
                $running = Get-Process -Id $GamePid -ErrorAction SilentlyContinue
                if (-not $running -or $running.Path -ne (Join-Path $game 'Defilade.exe')) { throw 'The menu instance is no longer running.' }
            }
            if ($task.action -eq 'update-manager') {
                if (-not $GamePid) { throw 'Start this update from the in-game manager.' }
                $asset = Search-DefiladeReleases $config.repository 'defilade_manager' | Where-Object id -ceq 'defilade_manager' | Select-Object -First 1
                if (-not $asset -or $asset.version -ne $task.version) { throw 'The available manager version changed. Check for updates again.' }
                if ([version]$asset.version -le [version]$config.version) { throw 'This manager update is already installed.' }
                $progress = @{ path="$Reply.progress.json"; index=1; count=1; title=$asset.title; size=$asset.size }
                [void](Install-DefiladeRelease $asset $game -Progress $progress -MenuGamePid $GamePid)
                @{ version=$asset.version }
            } else { Apply-Selection $task }
        }
        default { throw 'Unknown mod manager operation.' }
    }
    Write-Reply $Reply @{ ok=$true; data=$result }
} catch { Write-Reply $Reply @{ ok=$false; error=$_.Exception.Message } }
