$ErrorActionPreference = 'Stop'
$manager = Import-Module (Join-Path $PSScriptRoot '../manager/ModManager.psm1') -Force -PassThru
$homeBefore = $env:DEFILADE_MANAGER_HOME
& $manager {
    param($root,$homeBefore)
    $base = Join-Path ([IO.Path]::GetTempPath()) 'DefiladeNetworkTests'
    $env:DEFILADE_MANAGER_HOME = New-WorkFolder $base
    try {
        $repo = $script:Catalog.repository
        $snapshot = Get-Text (Join-Path $root 'release-catalog.json')
        $state = @{ calls=0; raw=0; failure=$true; invalid=$false }
        function Invoke-WebRequest($Uri,$Headers,$TimeoutSec,[switch]$UseBasicParsing) {
            if ($Uri -like 'https://api.github.com/*') {
                $state.calls++
                if ($state.failure) {
                    $ex = [Exception]::new('HTTP 403')
                    Add-Member -InputObject $ex -NotePropertyName Response -NotePropertyValue @{
                        StatusCode=403; Headers=@{'X-RateLimit-Remaining'='0'; 'X-RateLimit-Reset'=[string]([DateTimeOffset]::UtcNow.ToUnixTimeSeconds()+300)}
                    }
                    throw $ex
                }
                $asset = @{ id=1; name='sample--2.1.0.zip'; digest='sha256:'+('a'*64); state='uploaded'; size=120 }
                $release = @{ tag_name='v2.1.0'; name='Sample'; assets=@($asset) }
                return @{Content=(ConvertTo-Json -InputObject @($release) -Depth 5);Headers=@{}}
            }
            if ($Uri -ne "https://raw.githubusercontent.com/$repo/master/release-catalog.json?manager=$($script:Catalog.version)") { throw "Unexpected host: $Uri" }
            $state.raw++
            if ($state.invalid) { return @{Content='{"schema":1,"repository":"other/repo","rows":[]}'} }
            @{Content=$snapshot}
        }
        $rows = @(Search-DefiladeReleases $repo '')
        if (-not $rows.Count -or -not $rows[0].snapshot -or -not (Test-ApiPaused)) { throw 'No rate limit fallback' }
        $managerRow = Search-DefiladeReleases $repo 'defilade_manager'
        if ($managerRow.id -ne 'defilade_manager' -or $state.calls -ne 1) { throw 'Manager update did not share the cooldown' }
        if ([long](Get-Text (Get-ApiPausePath)) -lt [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()+280) { throw 'Reset time ignored' }
        foreach ($row in $rows) {
            $link = Get-ReleaseLink $row 'zip'
            if ($link -cne "https://github.com/$repo/releases/download/$($row.tag)/$($row.id)--$($row.version).zip") { throw "Unexpected direct path: $link" }
        }
        $managerRow.tag = '../other'
        if (Get-ReleaseLink $managerRow 'zip') { throw 'Untrusted tag accepted' }
        $state.invalid = $true
        $failed = $false
        try { Search-DefiladeReleases $repo '' } catch { $failed = $_.Exception.Message -like '*backup catalog unavailable*' }
        if (-not $failed) { throw 'Invalid fallback accepted' }
        $failed = $false
        try { Search-DefiladeReleases 'example/another' '' } catch { $failed = $_.Exception.Message -like '*403*' }
        if (-not $failed -or $state.raw -ne 3) { throw 'Fallback leaked to another repository' }
        Write-Json (Get-ApiPausePath) 1
        $state.failure = $false
        $fresh = Search-DefiladeReleases $repo ''
        if ($fresh.id -ne 'sample' -or $fresh.snapshot -or $fresh.tag -ne 'v2.1.0') { throw 'Live API did not recover' }
        'PASS 403 fallback, cooldown, manager lookup, direct links, repository isolation and API recovery'
    } finally {
        Remove-WorkFolder $base $env:DEFILADE_MANAGER_HOME
        $env:DEFILADE_MANAGER_HOME = $homeBefore
    }
} (Split-Path -Parent $PSScriptRoot) $homeBefore
