$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem
$script:Utf8 = [Text.UTF8Encoding]::new($false)
$script:ManagerId = 'defilade_manager'
$script:Catalog = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'version.json') -Raw -Encoding UTF8 | ConvertFrom-Json
# Local filesystem migration and obsolete-package safety rules. Never delegate
# replacement of installed folders to a remote catalog or release body.
$script:Migration = @'
{
 "merged": {
  "defilade_ai_parity": {
   "into": "defilade_lan",
   "since": "2.83.0"
  },
  "reliable_attack": {
   "into": "defilade_unit_ai_control",
   "since": "1.0.0",
   "flag": "attack",
   "previous": {
    "defilade_tank_control": "2.0.0"
   }
  },
  "vehicle_reverse": {
   "into": "defilade_unit_ai_control",
   "since": "1.0.0",
   "flag": "reverse",
   "previous": {
    "defilade_tank_control": "2.0.0"
   }
  },
  "reliable_boarding": {
   "into": "defilade_unit_ai_control",
   "since": "1.0.0",
   "flag": "boarding",
   "previous": {
    "defilade_unit_ai": "1.0.0",
    "defilade_tank_control": "3.0.0"
   }
  },
  "vehicle_service": {
   "into": "defilade_unit_ai_control",
   "since": "1.0.0",
   "flag": "maintenance",
   "previous": {
    "defilade_unit_ai": "1.0.0",
    "defilade_tank_control": "3.0.0"
   }
  },
  "ready_strength": {
   "into": "defilade_unit_ai_control",
   "since": "1.0.0",
   "flag": "readiness",
   "previous": {
    "defilade_unit_ai": "1.0.0",
    "defilade_tank_control": "3.0.0"
   }
  },
  "defilade_unit_ai": {
   "into": "defilade_unit_ai_control",
   "since": "1.0.0",
   "flag": "unit_ai",
   "features": [
    "boarding.gd",
    "maintenance.gd",
    "readiness.gd"
   ],
   "previous": {
    "defilade_tank_control": "3.0.0"
   }
  },
  "aa_scud_intercept": {
   "into": "defilade_unit_ai_control",
   "since": "1.0.0",
   "flag": "intercept",
   "previous": {
    "defilade_tank_control": "3.0.0"
   }
  },
  "direct_range": {
   "into": "defilade_unit_ai_control",
   "since": "1.0.0",
   "flag": "ranges",
   "features": [
    "ranges.gd",
    "balance.cfg",
    "ranges.csv",
    "weapon_balance.gd",
    "weapon_balance.json",
    "fire_priority.gd"
   ],
   "previous": {
    "defilade_tank_control": "3.0.0"
   }
  },
  "base_buffer": {
   "into": "defilade_gameplay_assists",
   "since": "1.0.0",
   "flag": "placement",
   "previous": {
    "defilade_unit_tooltips": "2.0.0"
   }
  },
  "defilade_perf_host": {
   "into": "defilade_performance_hosting",
   "since": "1.0.0",
   "flag": "dedicated_host",
   "features": [
    "dedicated_host.gd",
    "host.cfg",
    "Start Host.cmd",
    "Stop Host.cmd",
    "Start-DefiladePerformanceHost.ps1"
   ],
   "previous": {
    "defilade_perf_auto": "7.0.0"
   }
  },
  "defilade_tank_control": {
   "into": "defilade_unit_ai_control",
   "since": "1.0.0",
   "primary": true,
   "features": [
    "main.gd",
    "attack.gd",
    "balance.cfg",
    "boarding.gd",
    "fire_priority.gd",
    "intercept.gd",
    "maintenance.gd",
    "manual_drive.gd",
    "native_patch.gd",
    "native_patch.json",
    "ranges.csv",
    "ranges.gd",
    "readiness.gd",
    "reverse.gd",
    "weapon_balance.gd",
    "weapon_balance.json"
   ],
   "companion": "direct_range_00_tank_control_bridge"
  },
  "defilade_unit_tooltips": {
   "into": "defilade_gameplay_assists",
   "since": "1.0.0",
   "primary": true,
   "features": [
    "main.gd",
    "placement.gd",
    "tooltips.gd"
   ]
  },
  "defilade_perf_auto": {
   "into": "defilade_performance_hosting",
   "since": "1.0.0",
   "primary": true,
   "features": [
    "main.gd",
    "LocalPair.ps1",
    "Start Host.cmd",
    "Start-DefiladePerformanceHost.ps1",
    "Stop Host.cmd",
    "battle_budget.gd",
    "dedicated_host.gd",
    "host.cfg",
    "lan_host.gd",
    "match_hook.gd",
    "match_hook.json",
    "parallel.gd",
    "pose_map.json",
    "preferences.gd",
    "sandbox_hook.json",
    "sandbox_tools.gd",
    "update_map.json"
   ],
   "companion": "defilade_00_perf_bridge"
  },
  "ai_grace": {
   "into": "defilade_match_trainer",
   "since": "1.0.0",
   "primary": true,
   "features": [
    "main.gd",
    "reinforcements.gd",
    "skirmish_tools.gd",
    "unit_protection.gd"
   ]
  }
 },
 "retired_builds": {
  "e3c1729890c5a114df2a3c3455e533b1d5d481d12423d3271c1580c125f6d599": [
   "china_armor_preview",
   "russian_armor"
  ],
  "715d46b6dae6ab18f26589eedf69af5a17c68b9b952bcd7109ee54ce87bfa7a6": [
   "china_armor_preview",
   "russian_armor"
  ]
 }
}
'@ | ConvertFrom-Json
function Get-LocalMigrationRules { $script:Migration }
$script:ManagerFiles = @('ModManager.psm1','GameBridge.ps1','main.gd','mod.cfg','version.json')
$script:LocalizationId = 'defilade_zh_cn'
$script:LocalizationFolder = 'Defilade-zh-CN'
$script:BootstrapFiles = @{
    'avrt.dll' = 'c39116e6ef4fbaa683cd9f63167a1ed952ca94877d9b0f693b6632fa7fa676a8'
    'icudt_godot.dat' = '64e407b570a21a4b740531a14cd95f0cefc46cef3d8224fd09a0dd386fb7016a'
}
function Get-GameBuild([string]$Game) {
    Get-Hash (Join-Path $Game 'Defilade.pck')
}

function Get-ModBuilds($Manifest) {
    if ($Manifest.game_sha256 -isnot [string] -or $Manifest.game_sha256 -cnotmatch '^[0-9a-f]{64}$') { return }
    $Manifest.game_sha256
    foreach ($hash in $Manifest.additional_game_sha256) {
        if ($hash -isnot [string] -or $hash -cnotmatch '^[0-9a-f]{64}$') { throw 'Invalid additional game build.' }
        $hash
    }
}

function Test-GameVersions($Rule,$Current) {
    $v = '(?:0|[1-9][0-9]{0,5})(?:\.(?:0|[1-9][0-9]{0,5})){2}'
    if ($Rule -isnot [string] -or $Rule.Length -gt 256 -or $Current -isnot [string] -or $Current -cnotmatch "\A$v\z") { return $false }
    if ($Rule -ceq '*') { return $true }
    if ($Rule -cmatch "\A>=($v)\z") { return [version]$Current -ge [version]$Matches[1] }
    if ($Rule -cmatch "\A>=($v) (<=?)($v)\z") {
        $low,$op,$high = [version]$Matches[1],$Matches[2],[version]$Matches[3]
        $actual = [version]$Current
        return $actual -ge $low -and ($actual -lt $high -or ($op -eq '<=' -and $actual -eq $high))
    }
    if ($Rule -cnotmatch "\A$v(?: \|\| $v)*\z") { return $false }
    return $Current -cin ($Rule -split ' \|\| ')
}

function Get-EditionId($Value) {
    # Godot round-trips JSON integers as 5246700.0. Windows PowerShell
    # preserves the decimal scale, so comparing interpolated strings fails.
    $id = [Convert]::ToString($Value, [Globalization.CultureInfo]::InvariantCulture)
    if ($id -cmatch '\A(5246700|5592220)(?:\.0+)?\z') { return $Matches[1] }
    return ''
}

function Assert-ModBuild($Manifest,[string]$Hash,$Runtime = $null,[switch]$ReleaseRow) {
    if ($Manifest.id -and $Manifest.id -in @($script:Migration.retired_builds.$Hash)) { throw "Retired for this game build: $($Manifest.id)" }
    $hasRule = if ($Manifest -is [System.Collections.IDictionary]) { $Manifest.Contains('game_versions') } else { $null -ne $Manifest.PSObject.Properties['game_versions'] }
    if ($hasRule) {
        # Known PCKs always win over a caller's runtime hint. New builds use the live game stamp.
        $known = $script:Catalog.builds.$Hash
        if ($known) {
            $app = if ($Hash -eq $script:Catalog.demo_hash) { 5592220 } else { 5246700 }
            $version = ($known -split ' ')[1]
        } else {
            $app = $Runtime.game_app_id
            $version = $Runtime.game_version
        }
        $edition = Get-EditionId $app
        if ($edition -and (Get-EditionId $Manifest.game_app_id) -ceq $edition -and (Test-GameVersions $Manifest.game_versions $version)) { return }
    } elseif ($ReleaseRow) {
        if ($Hash -in @($Manifest.builds)) { return }
    } elseif ($Hash -in @(Get-ModBuilds $Manifest)) { return }
    throw "Incompatible or unspecified game build: $($Manifest.id). Check the mod version."
}

function Assert-DependencyVersion($Manifest,$Dependency) {
    $minimum = $Manifest.minimum_versions.($Dependency.id)
    if ($minimum -and [version]$Dependency.version -lt [version]$minimum) {
        throw "Dependency update required: $($Dependency.id) >= $minimum"
    }
}

function Get-ManagerHome {
    if ($env:DEFILADE_MANAGER_HOME) { return [IO.Path]::GetFullPath($env:DEFILADE_MANAGER_HOME) }
    Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'DefiladeModManager'
}

function Find-DefiladeGames([string]$Steam, [switch]$Details) {
    if (-not $Steam) { $Steam = (Get-ItemProperty -LiteralPath 'HKCU:\Software\Valve\Steam' -ErrorAction SilentlyContinue).SteamPath }
    if (-not $Steam) { return }
    $roots = @($Steam)
    $vdf = Join-Path $Steam 'steamapps/libraryfolders.vdf'
    if ([IO.File]::Exists($vdf)) {
        $roots += [regex]::Matches([IO.File]::ReadAllText($vdf), '"path"\s+"([^"]+)"') |
            ForEach-Object { $_.Groups[1].Value.Replace('\\','\') }
    }
    $seen = @{}
    foreach ($app in '5246700','5592220') {
        foreach ($root in $roots) {
            $acf = Join-Path $root "steamapps/appmanifest_$app.acf"
            if (-not [IO.File]::Exists($acf)) { continue }
            $data = Get-Text $acf
            if ($data -notmatch ('"appid"\s+"'+$app+'"') -or $data -notmatch '"installdir"\s+"([^"\\/:]+)"') { continue }
            $folder = $Matches[1]
            if ($folder -in '.','..') { continue }
            $dir = [IO.Path]::GetFullPath((Join-Path $root "steamapps/common/$folder"))
            if ($seen[$dir] -or -not [IO.File]::Exists((Join-Path $dir 'Defilade.exe')) -or -not [IO.File]::Exists((Join-Path $dir 'Defilade.pck'))) { continue }
            $seen[$dir] = $true
            if ($Details) {
                $edition = if ($app -eq '5592220') { 'Defilade Demo' } else { 'Defilade (Early Access)' }
                [pscustomobject]@{ Edition=$edition; Path=$dir; AppId=$app }
            } else { $dir }
        }
    }
}

function Get-DefiladePath([string]$GamePath) {
    if (-not $GamePath) {
        $choices = @(Find-DefiladeGames)
        if ($choices.Count -gt 1) { throw 'Both editions found. Specify -GamePath or use Setup.ps1 to choose one.' }
        $GamePath = $choices | Select-Object -First 1
    }
    if (-not $GamePath) { throw 'Select the installed Defilade or Defilade Demo folder with -GamePath.' }
    $path = (Get-Item -LiteralPath $GamePath).FullName
    foreach ($file in 'Defilade.exe','Defilade.pck') {
        if (-not [IO.File]::Exists((Join-Path $path $file))) { throw 'Select the folder containing Defilade.exe and Defilade.pck.' }
    }
    $path
}

function Get-Text([string]$Path) { [IO.File]::ReadAllText($Path, $script:Utf8) }
function Get-Hash([string]$Path) {
    $stream = [IO.File]::OpenRead($Path)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { [BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-','').ToLowerInvariant() }
    finally { $sha.Dispose(); $stream.Dispose() }
}
function Validate-Id([string]$Id) {
    if ($Id -cnotmatch '^[a-z][a-z0-9_]{1,47}$') { throw "Invalid package or folder ID: $Id" }
}
function Get-SafeChild([string]$Root, [string]$Relative) {
    if ($Relative -notmatch '\A[A-Za-z0-9_.()\-\p{L}\p{N} /]+\z') { throw "Invalid relative path: $Relative" }
    foreach ($part in ($Relative.TrimEnd('/') -split '/')) {
        if (-not $part -or $part -in '.','..' -or $part -match '[. ]$|^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(\.|$)') { throw "Unsafe relative path: $Relative" }
    }
    $candidate = [IO.Path]::GetFullPath((Join-Path $Root $Relative))
    if (-not $candidate.StartsWith($Root.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'Package path escapes its folder.' }
    $candidate
}

function Assert-SafeDirectory([string]$Path) {
    if ([IO.Directory]::Exists($Path) -and ((Get-Item -Force -LiteralPath $Path).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Linked directory is outside the manager's ownership: $Path"
    }
}

function Get-ModDirectory([string]$Game,[string]$Id) {
    Validate-Id $Id
    if ($Id -eq $script:LocalizationId) { return (Get-SafeChild $Game $script:LocalizationFolder) }
    Get-SafeChild (Join-Path $Game 'mods') $Id
}

function Get-ModConfig([string]$Directory,[string]$Id) {
    if ($Id -eq $script:LocalizationId) { return (Join-Path $Directory 'settings.cfg') }
    Join-Path $Directory 'mod.cfg'
}

function Write-Json([string]$Path, $Value) {
    $stage = "$Path.$([Guid]::NewGuid().ToString('N')).tmp"
    try {
        [IO.File]::WriteAllText($stage, ($Value | ConvertTo-Json -Depth 10), $script:Utf8)
        if ([IO.File]::Exists($Path)) {
            [IO.File]::Replace($stage,$Path,"$stage.bak")
            [IO.File]::Delete("$stage.bak")
        } else { [IO.File]::Move($stage,$Path) }
    } finally { [IO.File]::Delete($stage) }
}

function New-WorkFolder([string]$Root) {
    [void][IO.Directory]::CreateDirectory($Root)
    $path = Get-SafeChild $Root ([Guid]::NewGuid().ToString('N'))
    [void][IO.Directory]::CreateDirectory($path)
    $path
}

function Remove-WorkFolder([string]$Root, [string]$Path) {
    if ((Split-Path -Parent ([IO.Path]::GetFullPath($Path))) -ne [IO.Path]::GetFullPath($Root) -or
        (Split-Path -Leaf $Path) -cnotmatch '^[a-f0-9]{32}$') { throw 'Refusing to clean an unexpected working folder.' }
    Assert-SafeDirectory $Path
    if ([IO.Directory]::Exists($Path)) { [IO.Directory]::Delete($Path,$true) }
}

function Expand-VerifiedZip([string]$Archive, [string]$Destination) {
    $zip = [IO.Compression.ZipFile]::OpenRead((Get-Item -LiteralPath $Archive).FullName)
    try {
        $seen = @{}
        $bytes = 0L
        foreach ($entry in $zip.Entries) {
            $relative = $entry.FullName.Replace('\','/')
            $path = Get-SafeChild $Destination $relative
            if ($seen.ContainsKey($path)) { throw "Duplicate archive entry: $relative" }
            $seen[$path] = $true
            $bytes += $entry.Length
            if ($bytes -gt 512MB -or $seen.Count -gt 12000) { throw 'Archive exceeds the supported size.' }
            if ($relative.EndsWith('/')) { continue }
            [void][IO.Directory]::CreateDirectory((Split-Path -Parent $path))
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,$path,$false)
        }
    } finally { $zip.Dispose() }
}

function Read-Manifest([string]$Directory) {
    $manifest = Get-Text (Join-Path $Directory 'manifest.json') | ConvertFrom-Json
    Validate-Id $manifest.id
    if ($manifest.schema -ne 1 -or $manifest.kind -notin 'mod','manager' -or $manifest.version -cnotmatch '^\d+\.\d+\.\d+$') { throw 'Unsupported package manifest.' }
    [void][version]$manifest.version
    $payload = Join-Path $Directory 'payload'
    $known = @{}
    foreach ($item in $manifest.files.PSObject.Properties) {
        $path = Get-SafeChild $payload $item.Name
        if ($known.ContainsKey($path) -or $item.Value -notmatch '^[a-f0-9]{64}$' -or (Get-Hash $path) -ne $item.Value) {
            throw "Package integrity check failed: $($item.Name)"
        }
        $known[$path] = $true
    }
    foreach ($file in Get-ChildItem -LiteralPath $payload -File -Recurse -Force) {
        if (-not $known.ContainsKey($file.FullName)) { throw "Undeclared package file: $($file.Name)" }
    }
    if ($manifest.kind -eq 'mod') {
        if (-not $known.Count -or $manifest.id -notin @($manifest.folders)) { throw 'Package must contain its primary mod folder.' }
        foreach ($folder in $manifest.folders) {
            Validate-Id $folder
            if ($folder -eq $script:ManagerId) { throw 'A mod package cannot replace the manager.' }
            if ($folder -eq $script:LocalizationId) {
                if ($manifest.id -ne $script:LocalizationId -or @($manifest.folders).Count -ne 1) { throw 'The localization package owns its own installation.' }
                foreach ($file in 'bootstrap.gd','settings.cfg','zh_catalog.json','zh_resources.zip') {
                    if (-not $known.ContainsKey((Get-SafeChild $payload "$folder/$file"))) { throw "Localization file is missing: $file" }
                }
            } elseif (-not $known.ContainsKey((Get-SafeChild $payload "$folder/mod.cfg"))) { throw "Missing Godot mod.cfg: $folder" }
        }
        foreach ($entry in Get-ChildItem -LiteralPath $payload -Force) {
            if (-not $entry.PSIsContainer -or $entry.Name -notin @($manifest.folders)) { throw "Undeclared mod folder: $($entry.Name)" }
        }
        foreach ($dependency in $manifest.requires) { Validate-Id $dependency }
    }
    $manifest
}

function Use-Game([string]$GamePath, [scriptblock]$Operation, [int]$MenuGamePid = 0) {
    $game = Get-DefiladePath $GamePath
    $exe = Join-Path $game 'Defilade.exe'
    if (Get-Process Defilade -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exe -and $_.Id -ne $MenuGamePid }) { throw 'Close the other Defilade instance or background host first.' }
    $mods = Join-Path $game 'mods'
    $state = Join-Path $game '.defilade-mod-manager'
    foreach ($folder in @($mods,$state,(Join-Path $state 'receipts'),(Join-Path $state 'recovery'))) {
        Assert-SafeDirectory $folder
        [void][IO.Directory]::CreateDirectory($folder)
    }
    $lock = [IO.File]::Open((Join-Path $state 'manage.lock'),'OpenOrCreate','ReadWrite','None')
    try { & $Operation $game $mods $state } finally { $lock.Dispose() }
}

function Read-Receipts([string]$Game) {
    $path = Join-Path $Game '.defilade-mod-manager/receipts'
    if ([IO.Directory]::Exists($path)) {
        Get-ChildItem -LiteralPath $path -File -Filter '*.json' | ForEach-Object { Get-Text $_.FullName | ConvertFrom-Json }
    }
}

function Get-Enabled([string]$Config) {
    if (-not [IO.File]::Exists($Config)) { return $true }
    (Get-Text $Config) -notmatch '(?im)^\s*enabled\s*=\s*false\s*(?:[;#].*)?$'
}

function Write-Enabled([string]$Config, [bool]$Enabled, [string]$SectionName = 'mod') {
    $flag = $Enabled.ToString().ToLowerInvariant()
    $text = if ([IO.File]::Exists($Config)) { Get-Text $Config } else { "[$SectionName]`r`n" }
    $section = [regex]::Match($text, ('(?im)^\[' + [regex]::Escape($SectionName) + '\][ \t]*(?=\r?$)'))
    if (-not $section.Success) { throw "Missing [$SectionName] section in $Config" }
    $at = $section.Index + $section.Length
    $next = [regex]::Match($text.Substring($at),'(?m)^\[')
    $end = if ($next.Success) { $at + $next.Index } else { $text.Length }
    $body = $text.Substring($at,$end-$at)
    if ($body -match '(?im)^[ \t]*enabled[ \t]*=') {
        $body = [regex]::Replace($body,'(?im)^[ \t]*enabled[ \t]*=[^\r\n]*',"enabled=$flag")
    } else { $body = "`r`nenabled=$flag" + $body + $(if (-not $body.EndsWith("`n")) { "`r`n" }) }
    [IO.File]::WriteAllText($Config,$text.Substring(0,$at) + $body + $text.Substring($end),$script:Utf8)
}

function Get-DefiladeMods([string]$GamePath) {
    $game = Get-DefiladePath $GamePath
    $mods = Join-Path $game 'mods'
    $managed = @{}
    foreach ($receipt in Read-Receipts $game) {
        foreach ($folder in $receipt.folders) { $managed[$folder] = $true }
        $directory = Get-ModDirectory $game $receipt.id
        if ([IO.Directory]::Exists($directory)) {
            $hot = $receipt.hot_reload -eq $true -and @($receipt.folders).Count -eq 1 -and -not @($receipt.requires | Where-Object { $_ }).Count -and
                $null -ne $receipt.files.PSObject.Properties["$($receipt.id)/main.gd"]
            $row = [pscustomobject]@{ id=$receipt.id; title=$receipt.title; version=$receipt.version; enabled=(Get-Enabled (Get-ModConfig $directory $receipt.id)); managed=$true; builds=@(Get-ModBuilds $receipt); hot_reload=$hot; startup_only=($receipt.id -eq $script:LocalizationId); requires=@($receipt.requires | Where-Object { $_ }) }
            if ($receipt.PSObject.Properties['game_versions']) {
                $row | Add-Member -NotePropertyMembers @{game_versions=$receipt.game_versions; game_app_id=$receipt.game_app_id}
            }
            $row
        }
    }
    $localization = Get-ModDirectory $game $script:LocalizationId
    if (-not $managed.ContainsKey($script:LocalizationId) -and [IO.File]::Exists((Join-Path $localization 'bootstrap.gd'))) {
        [pscustomobject]@{ id=$script:LocalizationId; title='Defilade zh-CN'; version=''; enabled=(Get-Enabled (Get-ModConfig $localization $script:LocalizationId)); managed=$false; startup_only=$true }
    }
    if ([IO.Directory]::Exists($mods)) {
        foreach ($item in Get-ChildItem -LiteralPath $mods -Directory) {
            if ($item.Name -ne $script:LocalizationId -and -not $managed.ContainsKey($item.Name) -and $item.Name -cmatch '^[a-z][a-z0-9_]{1,47}$') {
                [pscustomobject]@{ id=$item.Name; title=$item.Name; version=''; enabled=(Get-Enabled (Join-Path $item.FullName 'mod.cfg')); managed=$false }
            }
        }
    }
}

function Get-ReleaseSkipReason([string]$Game, $Receipt, [version]$ReleaseVersion) {
    $installedVersion = $null
    if (-not $Receipt -or -not [version]::TryParse([string]$Receipt.version, [ref]$installedVersion)) { return '' }
    if ($installedVersion -gt $ReleaseVersion) { return 'newer' }
    if ($installedVersion -lt $ReleaseVersion -or -not $Receipt.files) { return '' }
    $directories = @{}
    foreach ($folder in $Receipt.folders) {
        $directory = Get-ModDirectory $Game $folder
        if (-not [IO.Directory]::Exists($directory)) { return '' }
        $directories[$folder] = $directory
    }
    # A receipt alone does not establish that a same-version installation can be skipped.
    foreach ($file in $Receipt.files.PSObject.Properties) {
        $folder, $relative = $file.Name -split '/', 2
        if (-not $directories.ContainsKey($folder) -or -not [IO.File]::Exists((Get-SafeChild $directories[$folder] $relative))) { return '' }
    }
    'current'
}

# Migration is defined by the installed manager, never by a downloaded mod or catalog.
function Get-MergedPackages($Game,$Manifest,$Receipts) {
    foreach ($item in $script:Migration.merged.PSObject.Properties) {
        $id = $item.Name
        $rule = $item.Value
        # An old offline collection can contain an intermediate generation of the merged package.
        $owners = @{$rule.into=$rule.since}
        if ($rule.previous) {
            foreach ($prior in $rule.previous.PSObject.Properties) { $owners[$prior.Name] = $prior.Value }
        }
        if ($id -eq $Manifest.id) {
            foreach ($owner in $Receipts) {
                if ($owners.ContainsKey($owner.id) -and [version]$owner.version -ge [version]$owners[$owner.id]) {
                    throw "$id is now included in $($owner.id)."
                }
            }
        }
        if (-not $owners.ContainsKey($Manifest.id) -or [version]$Manifest.version -lt [version]$owners[$Manifest.id]) { continue }
        $dir = Get-ModDirectory $Game $id
        Assert-SafeDirectory $dir
        $old = $Receipts | Where-Object id -eq $id | Select-Object -First 1
        if (-not $old -and -not [IO.Directory]::Exists($dir)) { continue }
        $folders = @($old.folders)
        $allowed = @($id)
        if ($rule.companion) { $allowed += $rule.companion }
        if (-not $old -or $old.maintainer -ne 'goodname427' -or $id -notin $folders -or
            $Manifest.maintainer -ne 'goodname427') { throw "Cannot automatically migrate an unmanaged package: $id" }
        foreach ($folder in $folders) {
            if ($folder -notin $allowed) { throw "Unexpected folder in legacy package: $folder" }
            Assert-SafeDirectory (Get-ModDirectory $Game $folder)
            foreach ($other in $Receipts) {
                if ($other.id -eq $id) { continue }
                if ($folder -in $other.folders) { throw "$($other.id) also owns $folder" }
                # Old performance host and its dependency are replaced in one transaction.
                if ($folder -in $other.requires -and $script:Migration.merged.($other.id).into -ne $Manifest.id) {
                    throw "$($other.id) still needs $folder"
                }
            }
        }
        $features = if ($rule.features) { $rule.features } elseif ($rule.flag) { "$($rule.flag).gd" } else { 'battle.gd' }
        foreach ($feature in $features) {
            if (-not $Manifest.files.PSObject.Properties["$($Manifest.id)/$feature"]) { throw "Missing replacement for $id ($feature)" }
        }
        [pscustomobject]@{ id=$id; flag=$rule.flag; folders=$folders; primary=$rule.primary; version=$old.version; enabled=Get-Enabled (Get-ModConfig $dir $id) }
    }
}

function Copy-ModOptions($Game,$Id,$Config,$Merged,$Existing) {
    # Only import keys already declared by this version. Keep its new defaults for other fields.
    if ($Id -notin 'ai_grace','defilade_play_modes','direct_range','defilade_unit_ai','defilade_tank_control','defilade_unit_tooltips','defilade_perf_auto','defilade_perf_host',
        'defilade_unit_ai_control','defilade_gameplay_assists','defilade_performance_hosting','defilade_match_trainer') { return }
    $values = @{}
    $sources = @($Id)
    if ($Id -eq 'defilade_play_modes') { $sources = @('ai_grace',$Id) }
    $primary = $Merged | Where-Object primary | Select-Object -First 1
    if ($primary -and -not $Existing) { Write-Enabled $Config $primary.enabled }
    # Prefer choices in the current folder over earlier generations.
    $sources = @($Merged | Where-Object { $_.primary -or $_.id -in 'defilade_unit_ai','direct_range' } | ForEach-Object { $_.id }) + $sources
    $files = switch ($Id) {
        'defilade_performance_hosting' { 'host.cfg' }
        'defilade_unit_ai_control' { 'balance.cfg'; 'ranges.csv' }
        'defilade_perf_host' { 'host.cfg' }
        'defilade_perf_auto' { 'host.cfg' }
        'defilade_tank_control' { 'balance.cfg'; 'ranges.csv' }
        'direct_range' { 'balance.cfg'; 'ranges.csv' }
    }
    foreach ($file in $files) {
        $dest = Join-Path (Split-Path -Parent $Config) $file
        if (-not [IO.File]::Exists($dest)) { continue }
        foreach ($sourceId in @($Id) + @($Merged | Where-Object { $_.primary -or $_.id -in 'defilade_perf_host','direct_range' } | ForEach-Object { $_.id })) {
            $source = Join-Path (Get-ModDirectory $Game $sourceId) $file
            if ([IO.File]::Exists($source)) {
                [IO.File]::Copy($source,$dest,$true)
                break
            }
        }
    }
    foreach ($sourceId in $sources) {
        $dir = Get-ModDirectory $Game $sourceId
        Assert-SafeDirectory $dir
        $old = Get-ModConfig $dir $sourceId
        if (-not [IO.File]::Exists($old)) { continue }
        foreach ($line in [IO.File]::ReadAllLines($old,$script:Utf8)) {
            if ($line -match '^\s*([a-z][a-z0-9_]*)\s*=\s*(true|false|-?[0-9]+(?:\.[0-9]+)?|"[a-z]+")\s*$' -and $matches[1] -ne 'enabled') {
                $values[$matches[1]] = $matches[2]
            }
        }
    }
    # A disabled primary must not silence separate features that were still enabled.
    if ($primary -and -not $Existing) { $Existing = $primary }
    if ($Existing -and -not (Get-Enabled $Config) -and ($Merged | Where-Object { $_.enabled -and -not $_.primary })) {
        if ($Id -in 'defilade_tank_control','defilade_unit_ai_control') {
            $values.manual_drive = 'false'
            if ([version]$Existing.version -ge [version]'2.0.0') {
                $values.attack = 'false'
                $values.reverse = 'false'
            }
            Write-Enabled $Config $true
        } elseif ($Id -in 'defilade_unit_tooltips','defilade_gameplay_assists') {
            $values.tooltips = 'false'
            Write-Enabled $Config $true
        }
    }
    foreach ($old in $Merged) {
        if ($old.flag) { $values[$old.flag] = $old.enabled.ToString().ToLowerInvariant() }
    }
    $text = Get-Text $Config
    foreach ($key in $values.Keys) {
        $text = [regex]::Replace($text, "(?m)^$key=[^\r\n]*", "$key=$($values[$key])")
    }
    [IO.File]::WriteAllText($Config,$text,$script:Utf8)
}

function Install-ModFolder([string]$GamePath, [string]$Source, $Manifest, [int]$MenuGamePid = 0, [string]$VerifiedHash, [switch]$FromRelease, $Runtime = $null) {
    Use-Game $GamePath {
        param($game,$mods,$state)
        $receipts = @(Read-Receipts $game)
        $existing = $receipts | Where-Object id -eq $Manifest.id | Select-Object -First 1
        if ($FromRelease) {
            $reason = Get-ReleaseSkipReason $game $existing $Manifest.version
            if ($reason) { return @{ skipped=$reason } }
        }
        $gameHash = if ($VerifiedHash) { $VerifiedHash } else { Get-GameBuild $game }
        Assert-ModBuild $Manifest $gameHash $Runtime
        foreach ($id in $Manifest.requires) {
            $dependency = $receipts | Where-Object id -eq $id | Select-Object -First 1
            if (-not $dependency) { throw "Install dependency first: $id" }
            Assert-ModBuild $dependency $gameHash $Runtime
            Assert-DependencyVersion $Manifest $dependency
            if (-not [IO.Directory]::Exists((Get-ModDirectory $game $id))) { throw "Install dependency first: $id" }
        }
        foreach ($receipt in $receipts) {
            if ($Manifest.id -in $receipt.requires) { Assert-DependencyVersion $receipt $Manifest }
        }
        $owners = @{}
        foreach ($receipt in $receipts) { foreach ($folder in $receipt.folders) { $owners[$folder] = $receipt.id } }
        foreach ($folder in @($Manifest.folders) + @($existing.folders) | Where-Object { $_ } | Select-Object -Unique) {
            if ($owners.ContainsKey($folder) -and $owners[$folder] -ne $Manifest.id) { throw "Folder already belongs to another package: $folder" }
            Assert-SafeDirectory (Get-ModDirectory $game $folder)
        }
        $merged = @(Get-MergedPackages $game $Manifest $receipts)
        $recoveryRoot = Join-Path $state 'recovery'
        $transaction = New-WorkFolder $recoveryRoot
        $stage = Join-Path $transaction 'incoming'
        [void][IO.Directory]::CreateDirectory($stage)
        $saved = @()
        $installed = @()
        $savedReceipts = @()
        try {
            foreach ($folder in $Manifest.folders) {
                $old = Get-ModDirectory $game $folder
                $new = Join-Path $stage $folder
                Copy-Item -LiteralPath (Join-Path $Source "payload/$folder") -Destination $stage -Recurse
                if ([IO.Directory]::Exists($old)) {
                    $oldConfig = Get-ModConfig $old $folder
                    $newConfig = Get-ModConfig $new $folder
                    if ($folder -eq $script:LocalizationId) {
                        if ([IO.File]::Exists($oldConfig)) { [IO.File]::Copy($oldConfig,$newConfig,$true) }
                    } elseif (-not (Get-Enabled $oldConfig)) { Write-Enabled $newConfig $false }
                }
            }
            Copy-ModOptions $game $Manifest.id (Join-Path $stage "$($Manifest.id)/mod.cfg") $merged $existing
            foreach ($old in $merged) {
                $id = $old.id
                [IO.File]::Move((Join-Path $state "receipts/$id.json"),(Join-Path $transaction "$id.json"))
                $savedReceipts += $id
            }
            foreach ($folder in @($Manifest.folders) + @($existing.folders) + @($merged | ForEach-Object { $_.folders }) | Where-Object { $_ } | Select-Object -Unique) {
                $directory = Get-ModDirectory $game $folder
                if ([IO.Directory]::Exists($directory)) {
                    [IO.Directory]::Move($directory,(Join-Path $transaction $folder))
                    $saved += $folder
                }
            }
            foreach ($folder in $Manifest.folders) {
                [IO.Directory]::Move((Join-Path $stage $folder),(Get-ModDirectory $game $folder))
                $installed += $folder
            }
            Write-Json (Join-Path $state "receipts/$($Manifest.id).json") $Manifest
        } catch {
            foreach ($folder in $installed) { [IO.Directory]::Move((Get-ModDirectory $game $folder),(Join-Path $stage $folder)) }
            foreach ($folder in $saved) { [IO.Directory]::Move((Join-Path $transaction $folder),(Get-ModDirectory $game $folder)) }
            foreach ($id in $savedReceipts) { [IO.File]::Move((Join-Path $transaction "$id.json"),(Join-Path $state "receipts/$id.json")) }
            throw
        } finally {
            if (-not @(Get-ChildItem -LiteralPath $stage -Force).Count) { [IO.Directory]::Delete($stage) }
            if (-not @(Get-ChildItem -LiteralPath $transaction -Force).Count) { [IO.Directory]::Delete($transaction) }
        }
        [pscustomobject]@{ id=$Manifest.id; version=$Manifest.version; backup=$(if($saved.Count){$transaction}) }
    } $MenuGamePid
}

function Set-DefiladeModEnabled([string]$GamePath,[string]$Id,[bool]$Enabled,[int]$MenuGamePid = 0,$Runtime = $null) {
    Validate-Id $Id
    Use-Game $GamePath {
        param($game,$mods,$state)
        $receipt = Read-Receipts $game | Where-Object id -eq $Id | Select-Object -First 1
        if ($receipt) { $folders = $receipt.folders } else { $folders = @($Id) }
        if ($Enabled) {
            if (-not $receipt) { throw "Unknown compatibility: $Id. Import a versioned mod ZIP first." }
            $gameHash = Get-GameBuild $game
            Assert-ModBuild $receipt $gameHash $Runtime
            foreach ($requirement in $receipt.requires) {
                $dep = Read-Receipts $game | Where-Object id -eq $requirement | Select-Object -First 1
                Assert-ModBuild $dep $gameHash $Runtime
                Assert-DependencyVersion $receipt $dep
                $dependency = Get-ModDirectory $game $requirement
                if (-not [IO.Directory]::Exists($dependency) -or -not (Get-Enabled (Get-ModConfig $dependency $requirement))) { throw "Enable dependency first: $requirement" }
            }
        }
        $original = @{}
        try {
            foreach ($folder in $folders) {
                $directory = Get-ModDirectory $game $folder
                Assert-SafeDirectory $directory
                if (-not [IO.Directory]::Exists($directory)) { throw "Mod folder does not exist: $folder" }
                $file = Get-ModConfig $directory $folder
                $original[$file] = if ([IO.File]::Exists($file)) { ,([IO.File]::ReadAllBytes($file)) }
                $section = if ($folder -eq $script:LocalizationId) { 'zh' } else { 'mod' }
                Write-Enabled $file $Enabled $section
            }
        } catch {
            foreach ($file in $original.Keys) {
                if ($null -eq $original[$file]) { [IO.File]::Delete($file) } else { [IO.File]::WriteAllBytes($file,$original[$file]) }
            }
            throw
        }
    } $MenuGamePid
}

function Remove-DefiladeMod([string]$GamePath,[string]$Id,[int]$MenuGamePid = 0) {
    Validate-Id $Id
    Use-Game $GamePath {
        param($game,$mods,$state)
        $record = Join-Path $state "receipts/$Id.json"
        $managed = [IO.File]::Exists($record)
        if ($managed) { $receipt = Get-Text $record | ConvertFrom-Json }
        else {
            if (-not [IO.Directory]::Exists((Get-ModDirectory $game $Id))) { throw "Mod is not installed: $Id" }
            foreach ($other in Read-Receipts $game) { if ($Id -in $other.folders) { throw "Use its parent package: $($other.id)" } }
            $receipt = @{ id=$Id; folders=@($Id) }
        }
        $location = New-WorkFolder (Join-Path $state 'recovery')
        $moved = @()
        try {
            foreach ($folder in $receipt.folders) {
                $directory = Get-ModDirectory $game $folder
                Assert-SafeDirectory $directory
                if ([IO.Directory]::Exists($directory)) {
                    [IO.Directory]::Move($directory,(Join-Path $location $folder))
                    $moved += $folder
                }
            }
            $archivedRecord = Join-Path $location 'receipt.json'
            if ($managed) { [IO.File]::Move($record,$archivedRecord) }
            else { Write-Json $archivedRecord $receipt }
        } catch {
            foreach ($folder in $moved) { [IO.Directory]::Move((Join-Path $location $folder),(Get-ModDirectory $game $folder)) }
            throw
        }
        $location
    } $MenuGamePid
}

function Install-ManagerFolder([string]$Source, $Manifest, [string]$GamePath, [int]$MenuGamePid = 0) {
    if ($Manifest.kind -ne 'manager' -or $Manifest.id -ne $script:ManagerId) { throw 'This is not a Mod Manager package.' }
    $payload = Join-Path $Source 'payload'
    if (@($Manifest.files.PSObject.Properties).Count -ne $script:ManagerFiles.Count) { throw 'Unexpected manager payload.' }
    foreach ($file in $script:ManagerFiles) {
        if (-not [IO.File]::Exists((Join-Path $payload $file))) { throw "Manager file is missing: $file" }
    }
    $packageConfig = Get-Text (Join-Path $payload 'version.json') | ConvertFrom-Json
    if ($packageConfig.version -cne $Manifest.version) { throw 'The manager package version does not match its version file.' }
    Use-Game $GamePath {
        param($game,$mods,$state)
        # Steam may replace the executable during a patch. Recognise the registered
        # EA installation as well as known standalone builds. Verify the loader itself below.
        $engine = Get-Hash (Join-Path $game 'Defilade.exe')
        if ($engine -notin @($packageConfig.loader_executables) -and
            $game -notin @(Find-DefiladeGames -Details | Where-Object AppId -eq '5246700' | ForEach-Object Path)) {
            throw "Unsupported Defilade executable for manager $($Manifest.version). Check Steam files and run Update Manager.cmd. Releases: https://github.com/$($script:Catalog.repository)/releases"
        }
        if ((Get-Item -LiteralPath (Join-Path $game 'Defilade.exe')).Length -eq 0) { throw 'Defilade.exe is empty. Verify the game files in Steam first.' }
        if ((Get-Item -LiteralPath (Join-Path $game 'Defilade.pck')).Length -eq 0) {
            throw 'Defilade.pck is empty. Verify the game files in Steam first.'
        }
        $target = Join-Path $mods $script:ManagerId
        Assert-SafeDirectory $target
        if ($MenuGamePid) {
            $instance = Get-Process -Id $MenuGamePid -ErrorAction SilentlyContinue
            if (-not $instance -or $instance.Path -ne (Join-Path $game 'Defilade.exe')) { throw 'Keep the game open until the manager update is installed.' }
            $installedConfig = Get-Text (Join-Path $target 'version.json') | ConvertFrom-Json
            if ([version]$Manifest.version -le [version]$installedConfig.version) { throw 'This manager update is already installed.' }
            if ($packageConfig.repository -cne $installedConfig.repository) { throw 'An in-game update cannot change the manager repository.' }
        }
        $stage = New-WorkFolder $state
        $previous = Join-Path $stage 'previous'
        $incoming = Join-Path $stage 'incoming'
        [void][IO.Directory]::CreateDirectory($incoming)
        $saved = $false
        $installed = $false
        $installedSupport = @()
        $support = @()
        $removeStage = $false
        try {
            foreach ($file in $script:ManagerFiles) { [IO.File]::Copy((Join-Path $payload $file),(Join-Path $incoming $file)) }
            foreach ($file in $script:BootstrapFiles.Keys) {
                if ([IO.File]::Exists((Join-Path $game $file))) {
                    if ((Get-Hash (Join-Path $game $file)) -ne $script:BootstrapFiles[$file]) { throw "Unknown existing loader file: $file. It was not replaced." }
                    continue
                }
                $sourceFile = Join-Path $Source "bootstrap/$file"
                if (-not [IO.File]::Exists($sourceFile)) {
                    if ($file -eq 'avrt.dll') { throw 'Use the complete manager ZIP with the Defilade mod loader for a fresh installation.' }
                    continue
                }
                if ((Get-Hash $sourceFile) -ne $script:BootstrapFiles[$file]) { throw "Invalid bootstrap file: $file" }
                [IO.File]::Copy($sourceFile,(Join-Path $stage $file))
                $support += $file
            }
            if ([IO.Directory]::Exists($target)) { [IO.Directory]::Move($target,$previous); $saved = $true }
            [IO.Directory]::Move($incoming,$target)
            $installed = $true
            foreach ($file in $support) {
                [IO.File]::Move((Join-Path $stage $file),(Join-Path $game $file))
                $installedSupport += $file
            }
            $removeStage = $true
        } catch {
            foreach ($file in $installedSupport) { [IO.File]::Delete((Join-Path $game $file)) }
            if ($installed) { [IO.Directory]::Move($target,$incoming) }
            if ($saved -and -not [IO.Directory]::Exists($target)) { [IO.Directory]::Move($previous,$target) }
            $removeStage = $true
            throw
        } finally {
            if ($removeStage) { Remove-WorkFolder $state $stage }
        }
        $target
    } $MenuGamePid
}

function Remove-DefiladeManager([string]$GamePath) {
    Add-Type -AssemblyName System.IO.Compression
    Use-Game $GamePath {
        param($game,$mods,$state)
        $receiptDir = Join-Path $state 'receipts'
        $receipts = @(Read-Receipts $game)
        $ids = @($script:ManagerId) + @($receipts | ForEach-Object { $_.folders })
        $roots = @($ids | Select-Object -Unique | ForEach-Object {
            $path = Get-ModDirectory $game $_
            if ([IO.Directory]::Exists($path)) { $path }
        })
        if (-not $roots.Count) { return }
        $export = Join-Path $state 'exports'
        Assert-SafeDirectory $export
        [void][IO.Directory]::CreateDirectory($export)
        $stamp = [datetime]::UtcNow.ToString('yyyyMMdd-HHmmss') + '-' + [Guid]::NewGuid().ToString('N').Substring(0,8)
        $archivePath = Join-Path $export "Defilade-Mod-Backup-$stamp.zip"
        $staged = "$archivePath.tmp"
        $sourceHashes = @{}
        $library = Join-Path $state 'library'
        Assert-SafeDirectory $library
        $archive = [IO.Compression.ZipFile]::Open($staged,[IO.Compression.ZipArchiveMode]::Create)
        try {
            foreach ($root in $roots) {
                Assert-SafeDirectory $root
                $leaf = Split-Path -Leaf $root
                foreach ($entry in Get-ChildItem -LiteralPath $root -Recurse -Force) {
                    if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Cannot archive a link: $($entry.FullName)" }
                    if (-not $entry.PSIsContainer) {
                        $relative = $entry.FullName.Substring($root.Length+1).Replace('\','/')
                        $name = if ($leaf -eq $script:LocalizationFolder) { "$leaf/$relative" } else { "mods/$leaf/$relative" }
                        $sourceHashes[$name] = Get-Hash $entry.FullName
                        [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive,$entry.FullName,$name)
                    }
                }
            }
            foreach ($receipt in Get-ChildItem -LiteralPath $receiptDir -File -Filter '*.json') {
                $name = "receipts/$($receipt.Name)"
                $sourceHashes[$name] = Get-Hash $receipt.FullName
                [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive,$receipt.FullName,$name)
            }
            if ([IO.Directory]::Exists($library)) {
                foreach ($file in Get-ChildItem -LiteralPath $library -Force) {
                    if ($file.PSIsContainer -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Unexpected offline library item.' }
                    $name = "library/$($file.Name)"
                    $sourceHashes[$name] = Get-Hash $file.FullName
                    [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive,$file.FullName,$name)
                }
            }
        } finally { $archive.Dispose() }
        $verify = [IO.Compression.ZipFile]::OpenRead($staged)
        $sha = [Security.Cryptography.SHA256]::Create()
        try {
            if (-not $sourceHashes.Count -or $verify.Entries.Count -ne $sourceHashes.Count) { throw 'The backup archive is incomplete.' }
            foreach ($item in $verify.Entries) {
                $stream = $item.Open()
                try { $actual = [BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-','').ToLowerInvariant() }
                finally { $stream.Dispose() }
                if ($actual -ne $sourceHashes[$item.FullName]) { throw "Backup integrity check failed: $($item.FullName)" }
            }
        } finally { $sha.Dispose(); $verify.Dispose() }
        [IO.File]::Move($staged,$archivePath)
        $stage = New-WorkFolder $state
        $moved = @()
        try {
            foreach ($root in $roots) {
                [IO.Directory]::Move($root,(Join-Path $stage (Split-Path -Leaf $root)))
                $moved += $root
            }
            if ([IO.Directory]::Exists($library)) { [IO.Directory]::Move($library,(Join-Path $stage 'library')) }
            [IO.Directory]::Move($receiptDir,(Join-Path $stage 'receipts'))
        } catch {
            foreach ($root in $moved) { [IO.Directory]::Move((Join-Path $stage (Split-Path -Leaf $root)),$root) }
            if ([IO.Directory]::Exists((Join-Path $stage 'library'))) { [IO.Directory]::Move((Join-Path $stage 'library'),$library) }
            throw
        } finally { Remove-WorkFolder $state $stage }
        $archivePath
    }
}

function Install-DefiladePackage([string]$Archive, [string]$GamePath, [string]$ExpectedId, [string]$ExpectedVersion, [switch]$ModsOnly, [int]$MenuGamePid = 0, $Progress = $null) {
    $root = Join-Path ([IO.Path]::GetTempPath().TrimEnd('\')) 'DefiladeModManager-downloads'
    Assert-SafeDirectory $root
    $stage = New-WorkFolder $root
    try {
        Write-TransferProgress $Progress 'unpacking'
        Expand-VerifiedZip $Archive $stage
        $manifest = Read-Manifest $stage
        if (($ExpectedId -and $manifest.id -cne $ExpectedId) -or ($ExpectedVersion -and $manifest.version -cne $ExpectedVersion)) {
            throw 'Downloaded package identity does not match the selected release.'
        }
        if ($MenuGamePid -and $manifest.kind -ne 'manager') { throw 'The manager updater only accepts manager packages.' }
        if ($manifest.kind -eq 'manager') {
            if ($ModsOnly) { throw 'Run the external manager update script.' }
            Write-TransferProgress $Progress 'installing'
            Install-ManagerFolder $stage $manifest $GamePath $MenuGamePid
        }
        else { Install-ModFolder $GamePath $stage $manifest }
    } finally { Remove-WorkFolder $root $stage }
}

function Get-GitHubHeaders([string]$Repository) {
    if ($Repository -cnotmatch '^[A-Za-z0-9-]+/[A-Za-z0-9_.-]+$' -or ($Repository.Split('/')[1] -in '.','..')) { throw 'Use an owner/repository name.' }
    @{
        Accept='application/vnd.github+json'
        'X-GitHub-Api-Version'='2022-11-28'
        'User-Agent'='Defilade-Mod-Manager'
    }
}

# The menu starts a new PowerShell process per operation. Share only the reset time.
function Get-ApiPausePath {
    Join-Path (Get-ManagerHome) 'github-rate-reset.txt'
}

function Test-ApiPaused {
    try {
        $path = Get-ApiPausePath
        if ([IO.File]::Exists($path)) {
            $remaining = [long](Get-Text $path) - [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
            return ($remaining -gt 0 -and $remaining -le 3700)
        }
    } catch { }
    return $false
}

function Set-ApiPause($Response) {
    try {
        $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
        $until = $now + 60
        if ($Response.Headers['X-RateLimit-Remaining'] -eq '0') {
            $reset = [long]$Response.Headers['X-RateLimit-Reset']
            if ($reset -gt $now) { $until = [Math]::Min($now + 3700L, $reset + 2L) }
        } elseif ($Response.Headers['Retry-After'] -match '^\d+$') {
            $until = $now + [Math]::Min(3600L, [long]$Response.Headers['Retry-After'])
        }
        $root = Get-ManagerHome
        Assert-SafeDirectory $root
        [void][IO.Directory]::CreateDirectory($root)
        Write-Json (Get-ApiPausePath) $until
    } catch { } # An unwritable cache must not prevent a catalog refresh.
}

function Get-ReleasePages([string]$Repository) {
    $headers = Get-GitHubHeaders $Repository
    $headers['Cache-Control'] = 'no-cache'
    $page = 1
    do {
        try {
            $response = Invoke-WebRequest -UseBasicParsing -Uri "https://api.github.com/repos/$Repository/releases?per_page=100&page=$page" -Headers $headers -TimeoutSec 12
        } catch {
            $status = [int]$_.Exception.Response.StatusCode
            if ($status -eq 404) { throw "Public GitHub repository unavailable: $Repository. Check the repository name and visibility." }
            if ($status -in 403,429) { Set-ApiPause $_.Exception.Response }
            throw
        }
        $response.Content | ConvertFrom-Json | ForEach-Object { $_ }
        $page++
    } while (($response.Headers['Link'] -join ',') -match 'rel="next"')
}

function Select-ReleaseRows($Repository,$Releases,$Query,[switch]$History) {
    $items = @{}
    $visibility = @{}
    $legacy = @{}
    # Match older immutable releases by their exact archive digests.
    foreach ($source in $Releases) {
        if ($source.draft -or $source.prerelease) { continue }
        foreach ($line in [regex]::Matches("$($source.body)",'<!--\s*defilade:legacy\s+([a-f0-9]{64})\s+([a-f0-9]{64}(?:,[a-f0-9]{64})*)\s*-->')) {
            foreach ($digest in $line.Groups[2].Value.Split(',')) { $legacy[$digest] = $line.Groups[1].Value }
        }
    }
    foreach ($release in $releases) {
        if ($release.draft -or $release.prerelease) { continue }
        # Stable release notes can retire an ID across every page, without deleting assets.
        foreach ($directive in [regex]::Matches("$($release.body)",'<!--\s*defilade:(unlist|relist)\s+([a-z][a-z0-9_]{1,47})\s*-->')) {
            $target = $directive.Groups[2].Value
            if ($target -eq $script:ManagerId) { continue }
            $published = [DateTimeOffset]::Parse([string]$release.published_at).UtcTicks
            if (-not $visibility[$target] -or $published -ge $visibility[$target].at) {
                $visibility[$target] = @{ at=$published; hidden=($directive.Groups[1].Value -eq 'unlist') }
            }
        }
        $descriptions = @{}
        foreach ($asset in $release.assets) {
            if ($asset.name -cmatch '^[a-z][a-z0-9_]{1,47}--\d+\.\d+\.\d+\.json$' -and
                $asset.state -eq 'uploaded' -and $asset.digest -match '^sha256:[a-f0-9]{64}$' -and $asset.size -le 64KB) {
                $descriptions[[IO.Path]::GetFileNameWithoutExtension($asset.name)] = $asset
            }
        }
        foreach ($asset in $release.assets) {
            if ($asset.name -cnotmatch '^([a-z][a-z0-9_]{1,47})--(\d+\.\d+\.\d+)\.zip$') { continue }
            $id = $matches[1]; $version = $matches[2]
            if ($asset.digest -notmatch '^sha256:[a-f0-9]{64}$' -or $asset.state -ne 'uploaded') { continue }
            if ($Query -and "$id $($release.name)".IndexOf($Query,[StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
            $info = $descriptions["$id--$version"]
            $key = if ($History -and $id -ne $script:ManagerId) { "$id/$version/$($asset.id)" } else { $id }
            if (-not $items.ContainsKey($key) -or [version]$items[$key].version -lt [version]$version -or
                ($items[$key].version -eq $version -and $info -and -not $items[$key].info_asset)) {
                $label = ([string]$asset.label) -split ' \| ', 2
                $title = if ($label[0].Trim()) { $label[0].Trim() } else { $id }
                $description = if ($label.Count -gt 1) { $label[1].Trim() } else { '' }
                # Current releases declare exact PCKs in their notes. Older, immutable assets
                # are mapped by verified archive digest, never by a tag or version range.
                $hashes = @()
                $pattern = '<!--\s*defilade:builds\s+' + [regex]::Escape("$id--$version") + '\s+([a-f0-9]{64}(?:,[a-f0-9]{64})*)\s*-->'
                if ([string]$release.body -cmatch $pattern) { $hashes = @($Matches[1].Split(',')) }
                elseif ($legacy.ContainsKey($asset.digest.Substring(7))) { $hashes = @($legacy[$asset.digest.Substring(7)]) }
                if ($Repository -eq $script:Catalog.repository -and $hashes.Count -eq 1 -and $hashes[0] -eq $script:Catalog.demo_hash) { continue }
                $minimum = @{}
                $requires = '<!--\s*defilade:requires\s+' + [regex]::Escape("$id--$version") + '\s+([a-z][a-z0-9_]{1,47})--(\d+\.\d+\.\d+)\s*-->'
                foreach ($directive in [regex]::Matches("$($release.body)",$requires)) {
                    $minimum[$directive.Groups[1].Value] = $directive.Groups[2].Value
                }
                $items[$key] = [pscustomobject]@{ id=$id; version=$version; builds=$hashes; minimum_versions=$minimum; title=$title; description=$description; release=$release.name; tag=[string]$release.tag_name; asset_id=[long]$asset.id; size=[long]$asset.size; digest=$asset.digest.Substring(7); repository=$Repository; info_asset=$info.id; info_digest=$(if ($info) { $info.digest.Substring(7) }) }
                $rules = [regex]::Matches("$($release.body)", '<!--\s*defilade:versions\s+' + [regex]::Escape("$id--$version") + '\s+([^\r\n]*?)\s*-->')
                if ($rules.Count) {
                    $compat = @{game_app_id=0; game_versions=''}
                    if ($rules.Count -eq 1 -and $rules[0].Groups[1].Value -cmatch '\A(5246700|5592220) (.{1,256})\z') {
                        $compat = @{game_app_id=[int]$Matches[1];game_versions=$Matches[2]}
                    }
                    $items[$key] | Add-Member -NotePropertyMembers $compat
                }
            }
        }
    }
    if (-not $History -and $Repository -eq $script:Catalog.repository) {
        foreach ($id in $script:Migration.merged.PSObject.Properties.Name) { $items.Remove($id) }
    }
    $items.Values | Where-Object {
        -not $visibility[$_.id].hidden -or ($History -and $Repository -eq $script:Catalog.repository -and $script:Migration.merged.PSObject.Properties[$_.id])
    } | Sort-Object id,@{Expression={[version]$_.version};Descending=$true},@{Expression={$_.asset_id};Descending=$true}
}

function Get-PublicCatalog($Repository,$Query,[switch]$History) {
    # Only the official repository publishes this snapshot. Never switch repositories on error.
    $uri = "https://raw.githubusercontent.com/$Repository/master/release-catalog.json?manager=$($script:Catalog.version)"
    $response = Invoke-WebRequest -Uri $uri -UseBasicParsing -TimeoutSec 12 -Headers @{'User-Agent'='Defilade-Mod-Manager'}
    $raw = if ($response.Content -is [byte[]]) { $script:Utf8.GetString($response.Content) } else { $response.Content }
    $catalog = $raw | ConvertFrom-Json
    if ($catalog.schema -ne 1 -or $catalog.repository -ne $Repository -or -not $catalog.rows) { throw 'Invalid backup catalog.' }
    $seen = @{}
    $rows = if ($History -and $catalog.history) { $catalog.history } else { $catalog.rows }
    foreach ($row in $rows) {
        $key = if ($History -and $row.id -ne $script:ManagerId) { "$($row.id)/$($row.asset_id)" } else { $row.id }
        Assert-ReleaseSelection $row
        if ($row.repository -ne $Repository -or $seen[$key] -or -not (Get-ReleaseLink $row 'zip')) { throw 'Invalid backup entry.' }
        $seen[$key] = $true
        if (@($row.builds).Count -eq 1 -and $row.builds -contains $script:Catalog.demo_hash) { continue }
        if (-not $History -and $script:Migration.merged.PSObject.Properties[$row.id]) { continue }
        if ($Query -and "$($row.id) $($row.release)".IndexOf($Query,[StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
        $row | Add-Member -NotePropertyName snapshot -NotePropertyValue $true -PassThru
    }
    if (-not $seen[$script:ManagerId]) { throw 'Missing manager in backup catalog.' }
}

function Search-DefiladeReleases([string]$Repository,[string]$Query,[switch]$History) {
    $null = Get-GitHubHeaders $Repository
    $official = $Repository -eq $script:Catalog.repository
    if (-not $official -or -not (Test-ApiPaused)) {
        try {
            # Buffer every page before emitting results. Never mix a partial API result with the snapshot.
            $pages = @(Get-ReleasePages $Repository)
            $rows = @(Select-ReleaseRows $Repository $pages $Query -History:$History)
            return $rows
        } catch {
            if (-not $official -or $_.Exception.Message -like 'Public GitHub repository unavailable:*') { throw }
        }
    }
    try {
        $backup = @(Get-PublicCatalog $script:Catalog.repository $Query -History:$History)
        return $backup
    } catch {
        throw "GitHub API and backup catalog unavailable. Retry later. $($_.Exception.Message)"
    }
}

function Get-ReleaseLink($Asset,[string]$Extension) {
    if (-not $Asset.tag -or $Asset.tag -cnotmatch '^[a-zA-Z0-9_-][a-zA-Z0-9_.+-]{0,127}$') { return }
    $null = Get-GitHubHeaders $Asset.repository
    Assert-ReleaseSelection $Asset
    "https://github.com/$($Asset.repository)/releases/download/$($Asset.tag)/$($Asset.id)--$($Asset.version).$Extension"
}

function Write-TransferProgress($Progress,[string]$Phase,[long]$Received = 0,[long]$Total = 0,[int]$Attempt = 1) {
    if (-not $Progress) { return }
    try {
        Write-Json $Progress.path @{
            phase=$Phase; title=$Progress.title; index=$Progress.index; count=$Progress.count
            received=$Received; total=$Total; attempt=$Attempt
        }
    } catch [IO.IOException] { }
    catch [UnauthorizedAccessException] { }
}

function Save-GitHubAsset([string]$Repository,[long]$AssetId,[string]$Digest,[string]$Path,[int]$Timeout = 180,$Progress = $null,$Asset = $null,[switch]$Info) {
    if ($AssetId -le 0 -or $Digest -cnotmatch '^[a-f0-9]{64}$') { throw 'Invalid GitHub asset selection.' }
    Write-TransferProgress $Progress 'connecting'
    $headers = Get-GitHubHeaders $Repository
    $buffer = [byte[]]::new(64KB)
    $api = "https://api.github.com/repos/$Repository/releases/assets/$AssetId"
    $extension = if ($Info) { 'json' } else { 'zip' }
    $direct = Get-ReleaseLink $Asset $extension
    $paused = Test-ApiPaused
    for ($attempt = 1; $attempt -le 3; $attempt++) {
        Write-TransferProgress $Progress 'connecting' 0 $Progress.size $attempt
        $response = $null
        $inputStream = $null
        $outputStream = $null
        $clock = [Diagnostics.Stopwatch]::StartNew()
        try {
            $useApi = -not $direct -or ($attempt -eq 2 -and -not $paused)
            $uri = if ($useApi) { $api } else { $direct }
            $request = [Net.HttpWebRequest][Net.WebRequest]::Create($uri)
            $request.Accept = 'application/octet-stream'
            $request.UserAgent = $headers['User-Agent']
            if ($useApi) { $request.Headers['X-GitHub-Api-Version'] = $headers['X-GitHub-Api-Version'] }
            $request.Timeout = [Math]::Min($Timeout, 30) * 1000
            $request.ReadWriteTimeout = [Math]::Min($Timeout, 20) * 1000
            $response = $request.GetResponse()
            $total = if ($response.ContentLength -gt 0) { $response.ContentLength } else { [long]$Progress.size }
            $inputStream = $response.GetResponseStream()
            $outputStream = [IO.File]::Create($Path)
            $received = 0L
            $lastReport = $clock.ElapsedMilliseconds
            Write-TransferProgress $Progress 'downloading' $received $total $attempt
            while (($count = $inputStream.Read($buffer, 0, $buffer.Length)) -gt 0) {
                $outputStream.Write($buffer, 0, $count)
                $received += $count
                $now = $clock.ElapsedMilliseconds
                if ($now -ge $Timeout * 1000) { throw [TimeoutException]::new('The download timed out.') }
                if ($Progress -and ($now - $lastReport -ge 250 -or $received -eq $total)) {
                    Write-TransferProgress $Progress 'downloading' $received $total $attempt
                    $lastReport = $now
                }
            }
            if ($total -gt 0 -and $received -ne $total) { throw [IO.IOException]::new('The download ended before the complete file arrived.') }
            break
        } catch {
            $cause = $_.Exception
            if ($cause -is [Management.Automation.MethodInvocationException]) { $cause = $cause.InnerException }
            $status = if ($cause -is [Net.WebException] -and $cause.Response) {
                $errorResponse = $cause.Response
                try {
                    if ($useApi -and [int]$errorResponse.StatusCode -in 403,429) {
                        Set-ApiPause $errorResponse
                        $paused = $true
                    }
                    $errorResponse.StatusCode
                } finally { $errorResponse.Dispose() }
            }
            $alternate = $direct -and ($useApi -or ($attempt -eq 1 -and -not $paused))
            if ($attempt -eq 3 -or ($status -and [int]$status -lt 500 -and -not $alternate)) { throw }
            Write-TransferProgress $Progress 'retrying' 0 $Progress.size ($attempt + 1)
            Start-Sleep -Seconds 1
        } finally {
            if ($outputStream) { $outputStream.Dispose() }
            if ($inputStream) { $inputStream.Dispose() }
            if ($response) { $response.Dispose() }
        }
    }
    Write-TransferProgress $Progress 'verifying' $received $total $attempt
    if ((Get-Hash $Path) -cne $Digest) { throw 'GitHub asset digest does not match the downloaded file.' }
}

function Get-DefiladeReleaseInfo($Asset) {
    $path = [IO.Path]::GetTempFileName()
    try {
        Save-GitHubAsset $Asset.repository $Asset.info_asset $Asset.info_digest $path 10 -Asset $Asset -Info
        if ((Get-Item -LiteralPath $path).Length -gt 64KB) { throw 'Description exceeds 64 KiB.' }
        $metadata = Get-Text $path | ConvertFrom-Json
        if ($metadata.schema -ne 1 -or $metadata.id -cne $Asset.id -or $metadata.version -cne $Asset.version) { throw 'Description identity does not match the package.' }
        [pscustomobject]@{
            title=[string]$metadata.title; description=[string]$metadata.description; maintainer=[string]$metadata.maintainer
            authors=@($metadata.authors | Where-Object { $_ } | ForEach-Object { [string]$_ }); hot_reload=($metadata.hot_reload -eq $true)
        }
    } finally { [IO.File]::Delete($path) }
}

function Assert-ReleaseSelection($Asset) {
    Validate-Id $Asset.id
    if ($Asset.version -cnotmatch '^\d+\.\d+\.\d+$' -or $Asset.digest -notmatch '^[a-f0-9]{64}$' -or [long]$Asset.asset_id -le 0) { throw 'Invalid release selection.' }
    [void][version]$Asset.version
}

function Install-DefiladeBatch([string]$GamePath, $Assets, $Archives, [int]$MenuGamePid, [string]$ProgressPath, $Runtime = $null) {
    $game = Get-DefiladePath $GamePath
    $receipts = @{}
    $ids = @{}
    $skipped = [Collections.Generic.List[object]]::new()
    foreach ($receipt in Read-Receipts $game) { $receipts[$receipt.id] = $receipt }
    $entries = @(
        foreach ($asset in $Assets) {
            Assert-ReleaseSelection $asset
            if ($ids.ContainsKey($asset.id)) { throw "Selected more than one version of $($asset.id)." }
            $ids[$asset.id] = $true
            $reason = Get-ReleaseSkipReason $game $receipts[$asset.id] $asset.version
            if ($asset.explicit_version -eq $true -and $reason -eq 'newer') { $reason = '' }
            if ($reason) { $skipped.Add(@{ id=$asset.id; ok=$true; skipped=$reason }) }
            else { $asset }
        }
        $Archives | Where-Object { $_ }
    )
    $skipped
    if (-not $entries.Count) { return }
    $root = Join-Path $game '.defilade-mod-manager'
    Assert-SafeDirectory $root
    [void][IO.Directory]::CreateDirectory($root)
    $stage = New-WorkFolder $root
    try {
        $remaining = [Collections.Generic.List[object]]::new()
        $gameHash = $null
        $index = 0
        foreach ($entry in $entries) {
            $index++
            $progress = $null
            $source = New-WorkFolder $stage
            $fromRelease = $entry -isnot [string]
            if (-not $fromRelease) {
                $archive = $entry
                if ($ProgressPath) { $progress = @{ path=$ProgressPath; index=$index; count=$entries.Count; title=[IO.Path]::GetFileName($archive) } }
            }
            else {
                $archive = "$source.zip"
                $title = if ($entry.title) { $entry.title } else { $entry.id }
                if ($ProgressPath) { $progress = @{ path=$ProgressPath; index=$index; count=$entries.Count; title=$title; size=$entry.size } }
                Save-GitHubAsset $entry.repository $entry.asset_id $entry.digest $archive -Progress $progress -Asset $entry
            }
            Write-TransferProgress $progress 'unpacking'
            Expand-VerifiedZip $archive $source
            $manifest = Read-Manifest $source
            if ($manifest.kind -ne 'mod') { throw 'Update the manager using its external script.' }
            if ($fromRelease) {
                if ($manifest.id -cne $entry.id -or $manifest.version -cne $entry.version) {
                    throw 'Downloaded package identity does not match the selected release.'
                }
            } else {
                if ($ids.ContainsKey($manifest.id)) { throw "Selected more than one version of $($manifest.id)." }
                $ids[$manifest.id] = $true
            }
            if (-not $gameHash) { $gameHash = Get-GameBuild $game }
            if ($fromRelease) {
                Assert-ModBuild $entry $gameHash $Runtime -ReleaseRow
                if ($entry.game_versions -and ($manifest.game_versions -cne $entry.game_versions -or (Get-EditionId $manifest.game_app_id) -cne (Get-EditionId $entry.game_app_id))) {
                    throw "Release compatibility differs from the downloaded manifest: $($entry.id)"
                }
            }
            Assert-ModBuild $manifest $gameHash $Runtime
            $remaining.Add(@{ source=$source; manifest=$manifest; fromRelease=($fromRelease -and $entry.explicit_version -ne $true) })
        }

        if ($ProgressPath) { Write-TransferProgress @{ path=$ProgressPath } 'preparing' }
        $folders = @{}
        $owners = @{}
        foreach ($receipt in Read-Receipts $game) {
            foreach ($folder in $receipt.folders) { $owners[$folder] = $receipt.id }
        }
        $modRoot = Join-Path $game 'mods'
        foreach ($folder in Get-ChildItem -LiteralPath $modRoot -Directory -ErrorAction SilentlyContinue) { $folders[$folder.Name] = $true }
        if ([IO.Directory]::Exists((Get-ModDirectory $game $script:LocalizationId))) { $folders[$script:LocalizationId] = $true }
        # Dependencies being updated in this batch must precede their dependants.
        foreach ($package in $remaining) {
            foreach ($folder in $package.manifest.folders) {
                if ($owners.ContainsKey($folder) -and $owners[$folder] -ne $package.manifest.id) { throw "Folder already belongs to another package: $folder" }
                Assert-SafeDirectory (Get-ModDirectory $game $folder)
                $owners[$folder] = $package.manifest.id
                $folders.Remove($folder)
            }
        }
        foreach ($item in $script:Migration.merged.PSObject.Properties) {
            if (-not $ids[$item.Name]) { continue }
            foreach ($target in @($item.Value.into) + @($item.Value.previous.PSObject.Properties.Name)) {
                if ($target -and $ids[$target]) { throw "Select $target without obsolete $($item.Name)." }
            }
        }
        # Import preparation settings before the trainer update removes its obsolete fields.
        $ordered = @()
        while ($remaining.Count) {
            $next = $remaining | Where-Object {
                if ($_.manifest.id -in 'ai_grace','defilade_match_trainer' -and $ids['defilade_play_modes'] -and -not $folders['defilade_play_modes']) { return $false }
                -not @($_.manifest.requires | Where-Object { -not $folders.ContainsKey($_) }).Count } | Select-Object -First 1
            if (-not $next) {
                $missing = $remaining[0].manifest.requires | Where-Object { -not $folders.ContainsKey($_) }
                throw "$($remaining[0].manifest.id) requires: $($missing -join ', ')"
            }
            $ordered += $next
            [void]$remaining.Remove($next)
            foreach ($folder in $next.manifest.folders) { $folders[$folder] = $true }
        }

        $index = 0
        foreach ($package in $ordered) {
            $index++
            $id = $package.manifest.id
            try {
                if ($ProgressPath) {
                    Write-TransferProgress @{ path=$ProgressPath; index=$index; count=$ordered.Count; title=$package.manifest.title } 'installing'
                }
                $installed = Install-ModFolder $game $package.source $package.manifest $MenuGamePid -VerifiedHash $gameHash -FromRelease:$package.fromRelease -Runtime $Runtime
                if ($installed.skipped) { @{ id=$id; ok=$true; skipped=$installed.skipped } }
                else { @{ id=$id; ok=$true } }
            } catch { @{ id=$id; ok=$false; error=$_.Exception.Message } }
        }
    } finally { Remove-WorkFolder $root $stage }
}

function Install-DefiladeRelease($Asset,[string]$GamePath,[switch]$DownloadOnly,$Progress = $null,[int]$MenuGamePid = 0) {
    Assert-ReleaseSelection $Asset
    if ($MenuGamePid -and ($DownloadOnly -or $Asset.id -ne $script:ManagerId)) { throw 'This entry point only installs manager updates.' }
    if (-not $DownloadOnly) {
        if ($Asset.id -eq $script:ManagerId) {
            $localVersion = Join-Path (Get-DefiladePath $GamePath) 'mods/defilade_manager/version.json'
            $installedVersion = if ([IO.File]::Exists($localVersion)) { (Get-Text $localVersion | ConvertFrom-Json).version }
        } else {
            $record = Get-DefiladeMods $GamePath | Where-Object id -ceq $Asset.id | Select-Object -First 1
            $installedVersion = $record.version
        }
        if ($installedVersion -and [version]$installedVersion -gt [version]$Asset.version) { throw 'The installed version is newer than the GitHub release.' }
    }
    $root = Join-Path ([IO.Path]::GetTempPath().TrimEnd('\')) 'DefiladeModManager-downloads'
    Assert-SafeDirectory $root
    $stage = New-WorkFolder $root
    try {
        $archive = Join-Path $stage 'asset.zip'
        Save-GitHubAsset $Asset.repository $Asset.asset_id $Asset.digest $archive -Progress $Progress -Asset $Asset
        if ($DownloadOnly) {
            Write-TransferProgress $Progress 'saving'
            $path = Join-Path (Get-ManagerHome) 'downloads'
            Assert-SafeDirectory $path
            [void][IO.Directory]::CreateDirectory($path)
            $destination = Join-Path $path "$($Asset.id)--$($Asset.version).zip"
            if ([IO.File]::Exists($destination) -and (Get-Hash $destination) -ne $Asset.digest) {
                $destination = Join-Path $path "$($Asset.id)--$($Asset.version)-$($Asset.asset_id).zip"
            }
            [IO.File]::Copy($archive,$destination,$true)
            $destination
        } else { Install-DefiladePackage $archive $GamePath $Asset.id $Asset.version -MenuGamePid $MenuGamePid -Progress $Progress }
    } finally { Remove-WorkFolder $root $stage }
}

Export-ModuleMember -Function Get-LocalMigrationRules, Find-DefiladeGames, Get-GameBuild, Get-ManagerHome, Get-DefiladePath, Get-DefiladeMods, Read-Manifest, Install-ManagerFolder, Remove-DefiladeManager, Install-DefiladePackage, Remove-DefiladeMod, Set-DefiladeModEnabled, Search-DefiladeReleases, Install-DefiladeRelease, Get-DefiladeReleaseInfo, Install-DefiladeBatch
