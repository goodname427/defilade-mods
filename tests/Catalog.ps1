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
