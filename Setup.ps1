[CmdletBinding()]
param([ValidateSet('Install','Update','Uninstall')][string]$Action='Install',[string]$GamePath)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'payload/ModManager.psm1') -Force
if (-not $GamePath) {
    $targets = @(Find-DefiladeGames)
    if ($targets.Count -gt 1) {
        for ($i=0; $i -lt $targets.Count; $i++) { Write-Host "[$($i+1)] $($targets[$i])" }
        $choice = Read-Host "Choose the game for $Action (Enter to cancel)"
        if ($choice -notmatch '^[1-9][0-9]*$' -or [int]$choice -gt $targets.Count) { throw 'Cancelled. No changes made.' }
        $GamePath = $targets[[int]$choice - 1]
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
        $config = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'payload/version.json') -Raw | ConvertFrom-Json
        $asset = Search-DefiladeReleases $config.repository 'defilade_manager' | Where-Object id -ceq 'defilade_manager' | Select-Object -First 1
        if (-not $asset) { throw 'No Mod Manager release found.' }
        $current = Join-Path $game 'mods/defilade_manager/version.json'
        if ([IO.File]::Exists($current) -and [version](Get-Content -LiteralPath $current -Raw | ConvertFrom-Json).version -ge [version]$asset.version) {
            Write-Output "Mod Manager $($asset.version) is already current."
        } else { Install-DefiladeRelease $asset $game }
    }
    Uninstall {
        $backup = Remove-DefiladeManager $game
        if ($backup) { Write-Output "Mod Manager and its managed mods were archived to: $backup" }
    }
}
