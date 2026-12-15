# Run after publishing stable releases. Output contains only public package metadata.
[CmdletBinding()]
param([string]$ReleasesFile)
$ErrorActionPreference = 'Stop'
$manager = Import-Module (Join-Path $PSScriptRoot 'manager/ModManager.psm1') -PassThru -Force
& $manager {
    param($source,$destination)
    $repo = $script:Catalog.repository
    $pages = if ($source) { Get-Text $source | ConvertFrom-Json } else { Get-ReleasePages $repo }
    $rows = @(Select-ReleaseRows $repo $pages '')
    if (-not ($rows | Where-Object id -eq $script:ManagerId)) { throw 'Missing public manager package' }
    foreach ($row in $rows) {
        if (-not (Get-ReleaseLink $row 'zip')) { throw "Invalid public package: $($row.id)" }
    }
    $history = @(Select-ReleaseRows $repo $pages '' -History)
    Write-Json $destination ([ordered]@{schema=1; repository=$repo; rows=$rows; history=$history})
    "Catalog contains $($rows.Count) packages including the manager"
} $ReleasesFile (Join-Path $PSScriptRoot 'release-catalog.json')
