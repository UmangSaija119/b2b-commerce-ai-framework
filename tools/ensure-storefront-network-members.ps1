# Ensure Customer Community Plus profiles are Experience site members via NetworkMemberGroup.
# Org / store names: -TargetOrg, -StoreName, -NetworkName, or project/config/sfdx-build.json (see templates/project/config/sfdx-build.example.json).
param(
    [string]$TargetOrg = "",
    [string]$StoreName = "",
    [string]$NetworkName = "",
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
if ([string]::IsNullOrWhiteSpace($NetworkName) -and $Config.store.networkName) {
    $NetworkName = [string]$Config.store.networkName
}
if ([string]::IsNullOrWhiteSpace($StoreName)) {
    Write-Error "Set -StoreName or store.webStoreName in project/config/sfdx-build.json"
}
if ([string]::IsNullOrWhiteSpace($NetworkName)) {
    Write-Error "Set -NetworkName or store.networkName in project/config/sfdx-build.json"
}

function Invoke-SfJson([string]$Soql) {
    $oldEap = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        $raw = (& sf data query -q $Soql --target-org $TargetOrg --json 2>$null | Out-String).Trim()
    } finally {
        $ErrorActionPreference = $oldEap
    }
    if ($LASTEXITCODE -ne 0) { throw "sf data query failed for: $Soql`n$raw" }
    return ($raw | ConvertFrom-Json)
}

$ws = Invoke-SfJson "SELECT Id FROM WebStore WHERE Name = '$StoreName' LIMIT 1"
if (-not $ws.result -or [int]$ws.result.totalSize -lt 1) {
    Write-Host "ensure-storefront-network-members: WebStore '$StoreName' not found - skip." -ForegroundColor Yellow
    exit 0
}
$wsStoreRecs = @($ws.result.records)
$storeId = [string]$wsStoreRecs[0].Id.Trim()

$networkMemberGroupNetworkId = $null
$wsn = Invoke-SfJson "SELECT NetworkId FROM WebStoreNetwork WHERE WebStoreId = '$storeId' LIMIT 1"
$wsnRecs = @($wsn.result.records)
if ($wsn.result -and $wsnRecs.Count -ge 1) {
    $nid = $wsnRecs[0].NetworkId
    if ($null -ne $nid -and "$nid".Trim().Length -ge 15) {
        $networkMemberGroupNetworkId = "$nid".Trim()
    }
}
if ([string]::IsNullOrWhiteSpace($networkMemberGroupNetworkId)) {
    $n = Invoke-SfJson "SELECT Id FROM Network WHERE Name = '$NetworkName' LIMIT 1"
    $nRecs = @($n.result.records)
    if ($n.result -and $nRecs.Count -ge 1) {
        $networkMemberGroupNetworkId = [string]$nRecs[0].Id.Trim()
    }
}
if ([string]::IsNullOrWhiteSpace($networkMemberGroupNetworkId)) {
    Write-Host "ensure-storefront-network-members: no Network for store (link site first) - skip." -ForegroundColor Yellow
    exit 0
}

$existing = Invoke-SfJson "SELECT ParentId FROM NetworkMemberGroup WHERE NetworkId = '$networkMemberGroupNetworkId'"
$have = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
foreach ($r in @($existing.result.records)) {
    if ($r.ParentId) { [void]$have.Add([string]$r.ParentId.Trim()) }
}

$profs = Invoke-SfJson "SELECT Id, Name FROM Profile WHERE Name IN ('Customer Community Plus Login User','Customer Community Plus User')"
$plist = @($profs.result.records)
if ($plist.Count -eq 0) {
    Write-Warning "No Customer Community Plus profiles found (names differ in this org?)."
    exit 0
}

foreach ($prof in $plist) {
    $profId = [string]$prof.Id.Trim()
    if ($have.Contains($profId)) {
        Write-Host "  OK: $($prof.Name) already a site member" -ForegroundColor DarkGray
        continue
    }
    $valuesArg = "NetworkId=$networkMemberGroupNetworkId ParentId=$profId"
    $createCmd = "sf data create record --sobject NetworkMemberGroup --values `"$valuesArg`" --target-org $TargetOrg"
    $oldEap = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        $createOut = cmd /c $createCmd 2>&1 | ForEach-Object { "$_" }
    } finally {
        $ErrorActionPreference = $oldEap
    }
    if ($LASTEXITCODE -ne 0) {
        $createStr = $createOut | Out-String
        if ($createStr -match "duplicate") {
            Write-Host "  OK: $($prof.Name) duplicate (already present)" -ForegroundColor DarkGray
            continue
        }
        throw "Failed to create NetworkMemberGroup for $($prof.Name): $createStr"
    }
    Write-Host "  Added NetworkMemberGroup: $($prof.Name)" -ForegroundColor Green
}

Write-Host ('ensure-storefront-network-members: done for NetworkId=' + $networkMemberGroupNetworkId) -ForegroundColor Cyan
