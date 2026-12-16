$ErrorActionPreference = 'Stop'
$module = Import-Module (Join-Path $PSScriptRoot '../manager/ModManager.psm1') -PassThru -Force
& $module {
    $game = New-WorkFolder (Join-Path ([IO.Path]::GetTempPath()) 'DefiladeBuildTests')
    try {
        $steam = Join-Path $game 'steamapps'
        $library = Join-Path $game 'second library'
        [void][IO.Directory]::CreateDirectory($steam)
        [IO.File]::WriteAllText("$steam/libraryfolders.vdf",('"path" "' + $library.Replace('\','\\') + '"'))
        foreach ($entry in @(@('5246700','Defilade',$game),@('5592220','Defilade Demo',$library))) {
            $app,$folder,$root = $entry
            $dir = Join-Path $root "steamapps/common/$folder"
            [void][IO.Directory]::CreateDirectory($dir)
            [IO.File]::WriteAllText("$root/steamapps/appmanifest_$app.acf",('"appid" "' + $app + '" "installdir" "' + $folder + '"'))
            foreach ($file in 'Defilade.exe','Defilade.pck') { [IO.File]::WriteAllText("$dir/$file",$app) }
        }
        $games = @(Find-DefiladeGames $game)
        if ($games.Count -ne 2 -or (Split-Path $games[0] -Leaf) -ne 'Defilade') { throw 'Steam discovery' }
        $details = @(Find-DefiladeGames $game -Details)
        if (($details.Path -join ';') -ne ($games -join ';') -or ($details.AppId -join ',') -ne '5246700,5592220' -or
            $details[0].Edition -notmatch 'Early Access' -or $details[1].Edition -notmatch 'Demo') { throw 'Setup target labels' }
        $ea = Get-GameBuild $games[0]
        $demo = Get-GameBuild $games[1]
        # A new release can recognise a build unknown to the running updater.
        $source = Join-Path $game 'manager-package'
        $payload = Join-Path $source 'payload'
        [void][IO.Directory]::CreateDirectory($payload)
        $files = @{}
        foreach ($name in $script:ManagerFiles) {
            [IO.File]::WriteAllText("$payload/$name",'fixture')
            $files[$name] = 'fixture'
        }
        $manifest = @{id=$script:ManagerId;kind='manager';version='9.0.0';files=[pscustomobject]$files}
        $engine = Get-Hash (Join-Path $games[0] 'Defilade.exe')
        Write-Json "$payload/version.json" @{version=$manifest.version;loader_executables=@($engine);builds=@{}}
        [IO.File]::WriteAllText("$($games[0])/Defilade.pck",'new resource update')
        $denied = $false
        try { Install-ManagerFolder $source $manifest $games[1] } catch { $denied = $_ -match 'Unsupported Defilade executable' }
        if (-not $denied) { throw 'Wrong target accepted by manager installer' }
        $reachedLoader = $false
        try { Install-ManagerFolder $source $manifest $games[0] } catch { $reachedLoader = $_ -match 'complete manager ZIP' }
        if (-not $reachedLoader) { throw 'Old updater blocked the new manager build' }
        # A registered Steam EA path can receive an engine hotfix without a manager release.
        function Find-DefiladeGames([switch]$Details) {
            [pscustomobject]@{Path=$games[0];AppId='5246700'}
            [pscustomobject]@{Path=$games[1];AppId='5592220'}
        }
        [IO.File]::WriteAllText("$($games[0])/Defilade.exe",'new Steam EA engine')
        $reachedLoader=$false
        try { Install-ManagerFolder $source $manifest $games[0] } catch { $reachedLoader = $_ -match 'complete manager ZIP' }
        if (!$reachedLoader) { throw 'Registered Steam update blocked' }
        $denied = $false
        try { Assert-ModBuild @{game_sha256=$ea} (Get-GameBuild $games[0]) } catch { $denied = $_ -match 'Incompatible' }
        if (-not $denied) { throw 'PCK update admitted an old mod' }
        $realEA = $script:Migration.retired_builds.PSObject.Properties.Name | Select-Object -First 1
        foreach ($id in 'china_armor_preview','russian_armor') {
            $denied = $false
            try { Assert-ModBuild @{id=$id;game_sha256=$realEA} $realEA } catch { $denied = $_ -match 'Retired' }
            if (-not $denied) { throw 'Retired EA skin accepted' }
            Assert-ModBuild @{id=$id;game_sha256=$script:Catalog.demo_hash} $script:Catalog.demo_hash
        }
        $dependent = @{minimum_versions=@{base='1.4.0'}}
        $denied = $false
        try { Assert-DependencyVersion $dependent @{id='base';version='1.3.0'} } catch { $denied = $_ -match 'Dependency update' }
        if (-not $denied) { throw 'Obsolete dependency accepted' }
        Assert-DependencyVersion $dependent @{id='base';version='1.4.0'}
        $ok = @{game_sha256=$demo; additional_game_sha256=@($ea)}
        Assert-ModBuild $ok $demo
        Assert-ModBuild $ok $ea
        foreach ($bad in @(@{},@{game_sha256=$demo},@{game_sha256=@($ea)},@{game_sha256=$demo;additional_game_sha256=@('bad')})) {
            $denied = $false
            try { Assert-ModBuild $bad $ea } catch { $denied = $true }
            if (-not $denied) { throw 'Unverified manifest accepted' }
        }
        $releases = foreach ($version in '0.9.0','0.10.0','1.0.0') {
            $hash = if ($version -eq '0.9.0') { $demo } else { $ea }
            $body = if ($version -ne '1.0.0') { "<!-- defilade:builds sample--$version $hash -->" }
            @{tag_name="v$version";body=$body;assets=@(@{name="sample--$version.zip";digest='sha256:'+('a'*64);id=8;size=40;state='uploaded'})}
        }
        $list = @(Select-ReleaseRows 'sample/other' $releases '' -History)
        if (($list.version -join ',') -ne '1.0.0,0.10.0,0.9.0' -or $list[0].builds.Count -or $list[1].builds[0] -ne $ea -or $list[2].builds[0] -ne $demo) { throw 'History order or compatibility' }
        if (@(Select-ReleaseRows 'sample/other' $releases '').Count -ne 1) { throw 'Legacy catalog' }
        $digest = 'a' * 64
        $releases[1].body += " <!-- defilade:requires sample--0.10.0 example--1.3.2 -->"
        $releases[0].body += " <!-- defilade:legacy $demo $digest -->"
        $list = @(Select-ReleaseRows 'sample/other' $releases '' -History)
        if ($list[0].builds[0] -ne $demo -or $list[1].minimum_versions.example -ne '1.3.2' -or $list[1].builds[0] -ne $ea) { throw 'Release metadata' }
        $legacyDemo = @{body="<!-- defilade:builds sample--1.0.0 $($script:Catalog.demo_hash) -->";assets=$releases[2].assets}
        if (@(Select-ReleaseRows $script:Catalog.repository @($legacyDemo) '' -History).Count) { throw 'Withdrawn Demo release visible' }
        if (@(Select-ReleaseRows 'example/other' @($legacyDemo) '' -History).Count -ne 1) { throw 'Other repository filtered' }
        $unknown = 'b' * 64
        $target = @{game_app_id=5246700;game_version='0.1.10'}
        foreach ($case in @(
            @('>=0.1.9',$true),@('>=0.1.10',$true),@('>=0.1.11',$false),@('>=',$false),@('>= 0.1.9',$false),
            @('*',$true),@('0.1.9 || 0.1.10',$true),@('0.1.9 || 0.1.11',$false),
            @('>=0.1.9 <=0.1.10',$true),@('>=0.1.9 <0.1.10',$false),@('>=0.1.10 <0.2.0',$true),
            @('0.1.10 || invalid',$false),@('0.1.010',$false),@('',$false),@('>=0.2.0 <=0.1.1',$false)
        )) {
            $rule,$allow = $case
            $pkg = @{id='example'; game_versions=$rule; game_app_id=5246700; game_sha256=$unknown}
            $ok = $true
            try { Assert-ModBuild $pkg $unknown $target } catch { $ok=$false }
            if ($ok -ne $allow) { throw "Wrong eligibility for rule '$rule'" }
        }
        $pkg.game_versions='>=0.1.238'
        foreach ($v in '0.1.238','0.1.241','0.2.0','1.0.0','10.20.30') {
            Assert-ModBuild $pkg $unknown @{game_app_id=5246700;game_version=$v} -ReleaseRow
        }
        foreach ($v in '0.1.237','0.1.9','0.1.0238','', '1.0.0-beta') {
            $denied=$false
            try { Assert-ModBuild $pkg $unknown @{game_app_id=5246700;game_version=$v} } catch { $denied=$true }
            if (!$denied) { throw "Accepted $v below floor or malformed" }
        }
        $pkg.game_versions='*'
        foreach ($hash in $unknown,$script:Catalog.demo_hash) {
            $denied=$false
            try { Assert-ModBuild $pkg $hash } catch { $denied=$true }
            if (!$denied) { throw 'Wildcard admitted unidentified game or Demo' }
        }
        $denied=$false
        try { Assert-ModBuild $pkg $script:Catalog.demo_hash $target } catch { $denied=$true }
        if (!$denied) { throw 'Runtime hint overrode known Demo hash' }
        $releases[2].body='<!-- defilade:versions sample--1.0.0 5246700 >=0.1.9 <0.2.0 -->'
        $current=@(Select-ReleaseRows $script:Catalog.repository @($releases[2]) '' -History)[0]
        if ($current.game_versions -cne '>=0.1.9 <0.2.0' -or $current.game_app_id -ne 5246700) { throw 'Lost version range' }
        Assert-ModBuild $current $unknown $target -ReleaseRow
        $row = '{"id":"sample","game_app_id":5246700.0,"game_versions":">=0.1.238 <=0.1.239"}' | ConvertFrom-Json
        $hash = $script:Catalog.builds.PSObject.Properties | Where-Object Value -like '*0.1.238 *' | Select-Object -First 1 -ExpandProperty Name
        Assert-ModBuild $row $hash -ReleaseRow
        foreach ($invalid in 5246700.1,5592220.0,'5246700.01',@('5246700'),$null) {
            $row.game_app_id = $invalid
            $denied = $false
            try { Assert-ModBuild $row $hash -ReleaseRow } catch { $denied = $true }
            if (!$denied) { throw "Invalid release edition accepted: $invalid" }
        }
        'PASS Godot release IDs on Windows PowerShell, fractions and wrong editions rejected'
        'PASS version list, inclusive and exclusive ranges, wildcard, edition isolation, live builds and legacy packages'
        'PASS dual Steam libraries, multi-build manifests, unknown build rejection and version history'
    } finally {
        Remove-WorkFolder (Join-Path ([IO.Path]::GetTempPath()) 'DefiladeBuildTests') $game
    }
}
