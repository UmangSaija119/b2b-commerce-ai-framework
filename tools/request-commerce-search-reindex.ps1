# Start a full Commerce Search index build via REST. Async (often 5–15+ minutes).
param(
    [string]$TargetOrg = "",
    [string]$StoreName = "",
    [object]$Config = $null
)

$ErrorActionPreference = "Stop"
. "$PSScriptRoot\Import-ProjectBuildConfig.ps1"
$repoRoot = Get-RepoRootFromTools -ToolsScriptRoot $PSScriptRoot
Set-Location $repoRoot

if (-not $Config) { $Config = Get-ProjectBuildConfig -RepoRoot $repoRoot }
$TargetOrg = Resolve-TargetOrg -ParamOrg $TargetOrg -Config $Config
if ([string]::IsNullOrWhiteSpace($TargetOrg)) {
    Write-Error "Set -TargetOrg or targetOrgAlias in project/config/sfdx-build.json"
}
if ([string]::IsNullOrWhiteSpace($StoreName) -and $Config.store.webStoreName) {
    $StoreName = [string]$Config.store.webStoreName
}
if ([string]::IsNullOrWhiteSpace($StoreName)) {
    Write-Error "Set -StoreName or store.webStoreName in project/config/sfdx-build.json"
}

$raw = sf data query -q "SELECT Id FROM WebStore WHERE Name = '$StoreName' LIMIT 1" --target-org $TargetOrg --json
if ($LASTEXITCODE -ne 0) { throw "sf data query failed: $raw" }
$q = $raw | ConvertFrom-Json

if ($null -eq $q.result) {
    Write-Host "request-commerce-search-reindex: no result from query - skip." -ForegroundColor Yellow
    exit 0
}
$ts = $q.result.totalSize
if ($null -eq $ts -or [int]$ts -lt 1) {
    Write-Host "request-commerce-search-reindex: WebStore '$StoreName' not found - skip." -ForegroundColor Yellow
    exit 0
}
$wid = $q.result.records[0].Id
$path = "services/data/v62.0/commerce/management/webstores/$wid/search/indexes"
Write-Host "request-commerce-search-reindex: POST $path" -ForegroundColor Cyan
sf api request rest $path --method POST --body "{}" --target-org $TargetOrg -i
if ($LASTEXITCODE -ne 0) {
    throw "sf api request rest failed"
}
Write-Host "request-commerce-search-reindex: index job accepted - allow several minutes for InProgress -> Complete." -ForegroundColor Green
