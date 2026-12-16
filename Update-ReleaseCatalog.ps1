# Publisher only. Without -Withdraw this rebuilds the public fallback index.
# Preview: .\Update-ReleaseCatalog.ps1 -Withdraw my_mod -Version 1.2.3
# Or use -AllVersions. Add -Apply with GH_TOKEN to delete and publish the index.
# -IncludeCollections also withdraws the listed legacy bundles that contain the target.
[CmdletBinding()]
param(
    [string]$ReleasesFile,
    [ValidatePattern('^[a-z][a-z0-9_]{1,47}$')][string]$Withdraw,
    [ValidatePattern('^\d+\.\d+\.\d+$')][string]$Version,
    [switch]$AllVersions,
    [switch]$Apply,
    [switch]$IncludeCollections,
    [string]$CollectionCache
)
$ErrorActionPreference = 'Stop'
if ($Withdraw) {
    if ($Withdraw -cnotmatch '\A[a-z][a-z0-9_]{1,47}\z' -or $Withdraw -eq 'defilade_manager') { throw 'Expected a mod ID.' }
    if ([bool]$Version -eq [bool]$AllVersions) { throw 'Specify exactly one of -Version or -AllVersions.' }
    if ($Apply -and $ReleasesFile) { throw 'Cannot delete from a saved release list.' }
} elseif ($Version -or $AllVersions -or $Apply -or $IncludeCollections -or $CollectionCache) {
    throw 'Specify -Withdraw with a mod ID.'
}

if ($ReleasesFile) { $ReleasesFile = (Resolve-Path -LiteralPath $ReleasesFile).Path }
if ($CollectionCache) { $CollectionCache = (Resolve-Path -LiteralPath $CollectionCache).Path }
$manager = Import-Module (Join-Path $PSScriptRoot 'manager/ModManager.psm1') -PassThru -Force
$repo = 'goodname427/defilade-mods'
$destination = Join-Path $PSScriptRoot 'release-catalog.json'
$pages = @(& $manager {
    param($source,$repo)
    if ($source) { foreach ($release in (Get-Text $source | ConvertFrom-Json)) { $release } } else { Get-ReleasePages $repo }
} $ReleasesFile $repo)

if ($Withdraw) {
    $versionPattern = if ($AllVersions) { '[0-9]+\.[0-9]+\.[0-9]+' } else { [regex]::Escape($Version) }
    $stem = [regex]::Escape($Withdraw) + '--' + $versionPattern
    $single = '\A' + $stem + '\.(zip|json)\z'
    $member = '\Apackages/(?:[0-9]+-)?' + $stem + '\.zip\z'
    $plan = @()
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    foreach ($release in $pages) {
        if ($release.draft) { continue }
        foreach ($asset in $release.assets) {
            $collection = $asset.name -cmatch '\ADefilade-Mod-Collection(?:-EA)?-v[0-9.]+(?:-r[0-9]+)?\.zip\z'
            if ($collection) {
                # Inspect actual package names, not the manager version or release tag.
                $file = if ($CollectionCache) { Join-Path $CollectionCache $asset.name }
                $temporary = !$file -or ![IO.File]::Exists($file)
                if ($temporary) { $file = [IO.Path]::GetTempFileName() }
                try {
                    if ($temporary) {
                        $url = "https://github.com/$repo/releases/download/$($release.tag_name)/$($asset.name)"
                        if ($url -cne $asset.browser_download_url) { throw 'Unexpected collection URL.' }
                        Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $file -TimeoutSec 60
                    }
                    if ("sha256:$((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash)" -ne $asset.digest) {
                        throw "Collection checksum mismatch: $($asset.name)"
                    }
                    $zip = [IO.Compression.ZipFile]::OpenRead($file)
                    try { $contains = @($zip.Entries | Where-Object FullName -CMatch $member).Count -gt 0 }
                    finally { $zip.Dispose() }
                } finally {
                    if ($temporary) { [IO.File]::Delete($file) }
                }
                if (!$contains) { continue }
            } elseif ($asset.name -cnotmatch $single) { continue }
            if ($release.immutable -or [long]$asset.id -le 0) { throw "Cannot withdraw $($asset.name) from $($release.tag_name)" }
            $plan += [pscustomobject]@{tag=$release.tag_name; name=$asset.name; id=[long]$asset.id; collection=$collection}
        }
    }
    if (!$plan.Count) { Write-Host 'No matching public attachments.'; return }
    if (!$Apply) { Write-Host 'Preview only. No changes.'; return $plan }
    $plan | Format-Table -AutoSize | Out-Host
    if ($plan.collection -contains $true -and !$IncludeCollections) {
        throw 'The listed collections also contain this mod. Review them before adding -IncludeCollections.'
    }
    if (!$env:GH_TOKEN) { throw 'Set GH_TOKEN for this publisher session.' }
    # Never push unrelated commits or use a token supplied to the player app.
    $remote = git -C $PSScriptRoot remote get-url --push origin
    if ($remote -notin @("https://github.com/$repo","https://github.com/$repo.git","git@github.com:$repo.git")) { throw 'Unexpected origin.' }
    $head = git -C $PSScriptRoot rev-parse HEAD
    $master = git -C $PSScriptRoot ls-remote origin refs/heads/master
    if (!$head -or !$master -or ($master -split '\s+')[0] -ne $head -or
        (git -C $PSScriptRoot branch --show-current) -ne 'master' -or (git -C $PSScriptRoot status --porcelain)) {
        throw 'Publish from a clean, up-to-date master checkout.'
    }
    $headers = @{Authorization="Bearer $env:GH_TOKEN"; 'User-Agent'='Defilade-Publisher'; Accept='application/vnd.github+json'}
    $failure = $null
    try {
        foreach ($item in $plan) {
            $uri = "https://api.github.com/repos/$repo/releases/assets/$($item.id)"
            $current = Invoke-RestMethod -Uri $uri -Headers $headers -Method Get -MaximumRedirection 0
            if ($current.name -cne $item.name -or $current.id -ne $item.id) { throw "Asset changed: $($item.name)" }
            $null = Invoke-RestMethod -Uri $uri -Headers $headers -Method Delete -MaximumRedirection 0
        }
    } catch { $failure = $_ }
    # Even after a partial failure, rebuild from GitHub's actual remaining assets.
    $pages = @(& $manager { param($repo) Get-ReleasePages $repo } $repo)
    $left = @($pages.assets | Where-Object { $_.id -in $plan.id -or $_.name -cmatch $single })
}

& $manager {
    param($pages,$destination,$repo)
    $rows = @(Select-ReleaseRows $repo $pages '')
    if (-not ($rows | Where-Object id -eq $script:ManagerId)) { throw 'Missing public manager package' }
    foreach ($row in $rows) {
        if (-not (Get-ReleaseLink $row 'zip')) { throw "Invalid public package: $($row.id)" }
    }
    $history = @(Select-ReleaseRows $repo $pages '' -History)
    Write-Json $destination ([ordered]@{schema=1; repository=$repo; rows=$rows; history=$history})
    "Catalog contains $($rows.Count) packages including the manager"
} $pages $destination $repo
if ($Apply) {
    git -C $PSScriptRoot diff --quiet -- release-catalog.json
    if ($LASTEXITCODE -eq 1) {
        git -C $PSScriptRoot commit -m "Refresh release index after withdrawing $Withdraw" -- release-catalog.json
        if ($LASTEXITCODE) { throw 'Index commit failed.' }
        git -C $PSScriptRoot push origin HEAD:master
        if ($LASTEXITCODE) { throw 'Index push failed.' }
    } elseif ($LASTEXITCODE) { throw 'Index check failed.' }
    if ($failure) { throw $failure }
    if ($left.Count) { throw 'Withdrawal incomplete. Check the remaining assets and retry.' }
}
