[CmdletBinding()]
param([ValidateSet('Install','Update','Uninstall')][string]$Action='Install',[string]$GamePath)
$ErrorActionPreference = 'Stop'
trap {
    if ($_.Exception.Message -match '^(Unsupported Defilade executable|Defilade\.pck is empty|Close the other Defilade)') {
        [Console]::Error.WriteLine($_.Exception.Message)
        exit 1
    }
    break
}
Import-Module (Join-Path $PSScriptRoot 'payload/ModManager.psm1') -Force
if (-not $GamePath) {
    $targets = @(Find-DefiladeGames -Details)
    if ($targets.Count -gt 1) {
        for ($i=0; $i -lt $targets.Count; $i++) { Write-Host "[$($i+1)] $($targets[$i].Edition)  $($targets[$i].Path)" }
        $choice = Read-Host "Choose the game for $Action (Enter to cancel)"
        if ($choice -notmatch '^[1-9][0-9]*$' -or [int]$choice -gt $targets.Count) { throw 'Cancelled. No changes made.' }
        $GamePath = $targets[[int]$choice - 1].Path
    }
}
$game = Get-DefiladePath $GamePath
Write-Host "$Action - $game"
switch ($Action) {
    Install {
        $manifest = Read-Manifest $PSScriptRoot
        Install-ManagerFolder $PSScriptRoot $manifest $game
    }
    Update {
        $config = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'payload/version.json') -Raw -Encoding UTF8 | ConvertFrom-Json
        $installed = [version]'0.0.0'
        $current = Join-Path $game 'mods/defilade_manager/version.json'
        if ([IO.File]::Exists($current)) {
            $installed = [version](Get-Content -LiteralPath $current -Raw -Encoding UTF8 | ConvertFrom-Json).version
        }
        $asset = $null
        try {
            $asset = Search-DefiladeReleases $config.repository 'defilade_manager' | Where-Object id -ceq 'defilade_manager' | Select-Object -First 1
        } catch {
            Write-Warning "Cannot check online releases. Comparing only with this package. $_"
        }
        $bundled = [version]$config.version
        if ($asset -and [version]$asset.version -gt $bundled -and [version]$asset.version -gt $installed) {
            Install-DefiladeRelease $asset $game
        } elseif ($bundled -gt $installed) {
            Install-ManagerFolder $PSScriptRoot (Read-Manifest $PSScriptRoot) $game
        } elseif ($asset) {
            Write-Output "Mod Manager $installed is already current."
        } else {
            Write-Output "No newer bundled version. Installed: $installed. Online version unknown."
        }
    }
    Uninstall {
        $backup = Remove-DefiladeManager $game
        if ($backup) { Write-Output "Mod Manager and its managed mods were archived to: $backup" }
    }
}
