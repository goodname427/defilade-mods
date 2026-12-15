$ErrorActionPreference = 'Stop'
$testPath = $PSScriptRoot
$manager = Import-Module (Join-Path $PSScriptRoot '../manager/ModManager.psm1') -Force -PassThru
& $manager {
    param($testPath)
    $root = Join-Path ([IO.Path]::GetTempPath()) 'DefiladeMigrationTests'
    $game = New-WorkFolder $root
    try {
        foreach ($file in 'Defilade.exe','Defilade.pck') { [IO.File]::WriteAllText((Join-Path $game $file),'test') }
        $src = Join-Path $game 'source'
        $payload = Join-Path $src 'payload'
        $id = 'defilade_unit_ai_control'
        $fixture = Join-Path $payload $id
        [void][IO.Directory]::CreateDirectory($fixture)
        foreach ($name in 'main.gd','boarding.gd','manual_drive.gd','attack.gd','readiness.gd','maintenance.gd','intercept.gd','reverse.gd','ranges.gd','balance.cfg','ranges.csv','weapon_balance.gd','weapon_balance.json','fire_priority.gd','native_patch.gd','native_patch.json') {
            [IO.File]::WriteAllText((Join-Path $fixture $name),'fixture')
        }
        [IO.File]::WriteAllText("$fixture/mod.cfg","[mod]`nenabled=true`nmanual_drive=true`nattack=true`nreverse=true`nunit_ai=true`nboarding=true`nmaintenance=true`nreadiness=true`nintercept=true`nranges=true`nshow_rings=true`n")
        $manifest = @{ game_sha256=(Get-GameBuild $game); id=$id; version='1.0.0'; folders=@($id); requires=@(); maintainer='goodname427'; files=[pscustomobject]@{ 'defilade_unit_ai_control/boarding.gd'='example' } }
        $dir = Get-ModDirectory $game 'reliable_boarding'
        $cfg = Join-Path $dir 'mod.cfg'
        [void][IO.Directory]::CreateDirectory($dir)
        Write-Enabled $cfg $false
        $old = @{ game_sha256=(Get-GameBuild $game); id='reliable_boarding'; version='1.0.1'; folders=@('reliable_boarding'); requires=@(); maintainer='goodname427' }
        $refused = $false
        try { Install-ModFolder $game $src $manifest } catch { $refused = $_.Exception.Message -like '*unmanaged*' }
        if (-not $refused -or -not (Test-Path -LiteralPath $cfg)) { throw 'Unmanaged directory was not protected' }
        $receipt = Join-Path $game '.defilade-mod-manager/receipts/reliable_boarding.json'
        Write-Json $receipt $old
        $fault = Join-Path $game ".defilade-mod-manager/receipts/$id.json"
        [void][IO.Directory]::CreateDirectory($fault)
        $failed = $false
        try { Install-ModFolder $game $src $manifest } catch { $failed = $true }
        if (-not $failed -or -not (Test-Path -LiteralPath $receipt) -or -not (Test-Path -LiteralPath $cfg) -or (Test-Path (Get-ModDirectory $game $id))) { throw 'Failed transaction did not roll back' }
        [IO.Directory]::Delete($fault)
        $installed = Install-ModFolder $game $src $manifest
        if ((Test-Path -LiteralPath $receipt) -or (Test-Path -LiteralPath $cfg) -or
            -not (Test-Path -LiteralPath (Join-Path $installed.backup 'reliable_boarding.json')) -or
            (Get-Text (Join-Path $game "mods/$id/mod.cfg")) -notmatch 'boarding=false') { throw 'Migration mismatch' }
        $refused = $false
        try { Install-ModFolder $game $src $old } catch { $refused = $_.Exception.Message -like '*now included*' }
        if (-not $refused) { throw 'Retired duplicate was not rejected' }
        # Upgrade a 1.4 installation with mixed preferences, then reinstall the same package.
        $primary = Join-Path $game "mods/$id/mod.cfg"
        $legacy = 'defilade_tank_control'
        $dir = Get-ModDirectory $game $legacy
        [IO.Directory]::Move((Get-ModDirectory $game $id),$dir)
        [IO.File]::Delete($fault)
        foreach ($name in 'balance.cfg','ranges.csv') { [IO.File]::Delete((Join-Path $dir $name)) }
        [IO.File]::WriteAllText((Join-Path $dir 'mod.cfg'),"[mod]`nenabled=false`nmanual_drive=true`nattack=true`nreverse=true`n")
        $bridge = 'direct_range_00_tank_control_bridge'
        [void][IO.Directory]::CreateDirectory((Get-ModDirectory $game $bridge))
        Write-Json (Join-Path $game ".defilade-mod-manager/receipts/$legacy.json") @{ id=$legacy; version='2.0.0'; folders=@($legacy,$bridge); requires=@(); maintainer='goodname427' }
        $prefs = @{
            defilade_unit_ai = "enabled=true`nboarding=true`nmaintenance=false`nreadiness=true"
            direct_range = "enabled=false`nshow_rings=false"
            aa_scud_intercept = 'enabled=false'
        }
        foreach ($key in $prefs.Keys) {
            $folder = Get-ModDirectory $game $key
            [void][IO.Directory]::CreateDirectory($folder)
            [IO.File]::WriteAllText((Join-Path $folder 'mod.cfg'),"[mod]`n$($prefs[$key])`n")
            Write-Json (Join-Path $game ".defilade-mod-manager/receipts/$key.json") @{ id=$key; version='1.0.0'; folders=@($key); requires=@(); maintainer='goodname427' }
        }
        [IO.File]::WriteAllText((Join-Path $game 'mods/direct_range/balance.cfg'),'; migration test')
        $refused = $false
        try { Install-ModFolder $game $src $manifest } catch { $refused = $_.Exception.Message -like '*Missing replacement*' }
        if (-not $refused) { throw 'Partial replacement should have been rejected' }
        $files = @{}
        foreach ($file in Get-ChildItem (Join-Path $payload $id) -File) { $files["$id/$($file.Name)"] = 'example' }
        $manifest.files = [pscustomobject]$files
        foreach ($pass in 1,2) {
            $null = Install-ModFolder $game $src $manifest
            if ([IO.Directory]::Exists($dir) -or [IO.Directory]::Exists((Get-ModDirectory $game $bridge))) { throw 'Legacy folder remained active' }
            $lines = [IO.File]::ReadAllLines($primary)
            foreach ($option in 'enabled=true','manual_drive=false','attack=false','reverse=false','unit_ai=true','boarding=true','maintenance=false','readiness=true','intercept=false','ranges=false','show_rings=false') {
                if ($option -notin $lines) { throw "Missing $option on install $pass" }
            }
            if ((Get-Text (Join-Path $game "mods/$id/balance.cfg")) -ne '; migration test') { throw 'Lost custom settings' }
        }
        'PASS multi-generation settings, partial replacement protection and reinstall'
        'PASS migration, backup, disabled feature, rollback, unmanaged directory and duplicate protection'
    } finally {
        Remove-WorkFolder $root $game
    }
} $testPath
