$ErrorActionPreference = 'Stop'
$manager = Import-Module (Join-Path $PSScriptRoot '../manager/ModManager.psm1') -PassThru -Force
& $manager {
    function Test-ApiPaused { return $false }
    function Invoke-WebRequest($Uri, $Headers, $TimeoutSec, [switch]$UseBasicParsing) {
        $assets = foreach ($name in 'keep','hide','restore','defilade_manager','vehicle_reverse','aa_scud_intercept','direct_range','base_buffer','defilade_perf_host','defilade_unit_ai','defilade_unit_tooltips','defilade_perf_auto','defilade_tank_control','ai_grace') {
            @{ name="$name--1.0.0.zip"; id=7; state='uploaded'; digest='sha256:' + ('a' * 64); size=80 }
        }
        if ($Uri -like '*page=1') {
            $pages = @(
                @{ name='news'; published_at='2026-02-02T05:00:00Z'; body='<!-- defilade:unlist hide --> <!-- defilade:relist restore --> <!-- defilade:unlist defilade_manager -->' }
                @{ name='preview'; prerelease=$true; published_at='2026-03-03T00:00:00Z'; body='<!-- defilade:unlist keep -->' }
            )
            $link = 'rel="next"'
        } else {
            $pages = @(@{ name='base'; assets=$assets; published_at='2026-01-01T00:00:00Z'; body='<!-- defilade:unlist restore -->' })
            $link = ''
        }
        @{ Content=(ConvertTo-Json -InputObject $pages -Depth 8); Headers=@{ Link=$link } }
    }
    $result = @(Search-DefiladeReleases $script:Catalog.repository '')
    if (($result.id -join ',') -ne 'defilade_manager,keep,restore') { throw "Catalog mismatch: $($result.id)" }
    if (@(Search-DefiladeReleases 'example/other' 'vehicle_reverse').Count -ne 1) { throw 'Merged IDs leaked between repositories.' }
    if (@(Search-DefiladeReleases $script:Catalog.repository 'hide').Count) { throw 'Query bypassed retirement.' }
    'PASS multi-page retirement, restoration, scope, prerelease, manager and query filtering'
}

# Exercise only the read-only publisher path against a synthetic release list.
$publisher = Join-Path $PSScriptRoot '../Update-ReleaseCatalog.ps1'
$temp = Join-Path ([IO.Path]::GetTempPath()) ("DefiladeCatalog-" + [guid]::NewGuid())
$fixture = Join-Path $temp 'releases.json'
$bundle = Join-Path $temp 'Defilade-Mod-Collection-EA-v1.0.0.zip'
[IO.Directory]::CreateDirectory($temp) | Out-Null
try {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [IO.Compression.ZipFile]::Open($bundle,'Create')
    try { $null = $zip.CreateEntry('packages/00-sample--1.0.0.zip') } finally { $zip.Dispose() }
    $assets = @(
        @{id=1; name='sample--1.0.0.zip'}, @{id=2; name='sample--1.0.0.json'},
        @{id=3; name='sample--1.0.1.zip'}, @{id=4; name='sample_extra--1.0.0.zip'},
        @{id=5; name='defilade_manager--1.0.0.zip'}, @{id=6; name=[IO.Path]::GetFileName($bundle); digest="sha256:$((Get-FileHash $bundle).Hash)"}
    )
    $data = @(@{tag_name='shared';assets=$assets},@{tag_name='older';assets=@(@{id=7;name='sample--0.9.0.zip'})})
    [IO.File]::WriteAllText($fixture,(ConvertTo-Json -InputObject $data -Depth 6))
    $argsPreview = @{ReleasesFile=$fixture; Withdraw='sample'; CollectionCache=$temp}
    $one = @(& $publisher @argsPreview -Version '1.0.0')
    $all = @(& $publisher @argsPreview -AllVersions)
    if (($one.id -join ',') -ne '1,2,6' -or ($all.id -join ',') -ne '1,2,3,6,7') { throw 'Withdrawal scope mismatch' }
    foreach ($flags in @(@{},@{Version='1.0.0';AllVersions=$true},@{Apply=$true;AllVersions=$true})) {
        $blocked = $false
        try { & $publisher @argsPreview @flags } catch { $blocked=$true }
        if (!$blocked) { throw 'Unsafe withdrawal request allowed' }
    }
    'PASS exact version and all versions, sibling packages, collections and preview-only fixtures'
} finally {
    [IO.File]::Delete($bundle)
    [IO.File]::Delete($fixture)
    [IO.Directory]::Delete($temp)
}
