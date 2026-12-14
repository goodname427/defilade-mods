[CmdletBinding()]
param([ValidateSet('Install','Update','Uninstall')][string]$Action='Install',[string]$GamePath)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'payload/ModManager.psm1') -Force
$game = Get-DefiladePath $GamePath
switch ($Action) {
    Install {
        $manifest = Read-Manifest $PSScriptRoot
        Install-ManagerFolder $PSScriptRoot $manifest $game (Join-Path $PSScriptRoot 'packages')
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
