# One-shot: bootstrap → seed → activation → publish → members → search → diagnose.
# Targets: pass -TargetOrg / -StoreName / -NetworkName or fill project/config/sfdx-build.json.
param(
    [string]$TargetOrg = "",
    [string]$StoreName = "",
    [string]$NetworkName = "",
    [int]$ActivationWaitSeconds = 45,
    [switch]$SkipBootstrap,
    [switch]$SkipSeed
)

$ErrorActionPreference = "Stop"
. "$PSScriptRoot\Import-ProjectBuildConfig.ps1"
$repoRoot = Get-RepoRootFromTools -ToolsScriptRoot $PSScriptRoot
Set-Location $repoRoot

$cfg = Get-ProjectBuildConfig -RepoRoot $repoRoot
$TargetOrg = Resolve-TargetOrg -ParamOrg $TargetOrg -Config $cfg
if ([string]::IsNullOrWhiteSpace($TargetOrg)) {
    Write-Error "Set -TargetOrg or targetOrgAlias in project/config/sfdx-build.json"
}
if ([string]::IsNullOrWhiteSpace($StoreName) -and $cfg.store.webStoreName) {
    $StoreName = [string]$cfg.store.webStoreName
}
if ([string]::IsNullOrWhiteSpace($NetworkName) -and $cfg.store.networkName) {
    $NetworkName = [string]$cfg.store.networkName
}
if ([string]::IsNullOrWhiteSpace($StoreName) -or [string]::IsNullOrWhiteSpace($NetworkName)) {
    Write-Error "Set -StoreName / -NetworkName or store section in project/config/sfdx-build.json"
}

sf org display --target-org $TargetOrg | Out-Null
if ($LASTEXITCODE -ne 0) {
    Write-Error "Org '$TargetOrg' not authorized. Run: sf org login web --alias $TargetOrg"
}

if (-not $SkipBootstrap) {
    & "$PSScriptRoot\bootstrap-b2b-org.ps1" -TargetOrg $TargetOrg
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

if (-not $SkipSeed) {
    Write-Host "== Full store seed (executeFullSetup) ==" -ForegroundColor Cyan
    sf apex run --file project/scripts/create-store-complete.apex --target-org $TargetOrg
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

Write-Host "== Waiting $ActivationWaitSeconds s for queueables (store activation) ==" -ForegroundColor Cyan
Start-Sleep -Seconds $ActivationWaitSeconds

Write-Host "== Store activation (sync + enqueue retry) ==" -ForegroundColor Cyan
sf apex run --file project/scripts/activate-commerce-store.apex --target-org $TargetOrg
if ($LASTEXITCODE -ne 0) {
    Write-Warning "activate-commerce-store.apex failed — check debug log."
}

Write-Host "== Shipping charge product + Cart Calculate extension map ==" -ForegroundColor Cyan
sf apex run --file project/scripts/ensure-shipping-charge-product.apex --target-org $TargetOrg
& "$PSScriptRoot\register-shipping-cart-extension.ps1" -TargetOrg $TargetOrg -StoreName $StoreName -Config $cfg
if ($LASTEXITCODE -ne 0) {
    Write-Warning "Shipping extension map failed — fix shippingCartCalculator in sfdx-build.json and rerun register script."
}

Write-Host "== Publish Experience site ==" -ForegroundColor Cyan
sf community publish --name $NetworkName --target-org $TargetOrg
if ($LASTEXITCODE -ne 0) {
    Write-Warning "community publish failed — verify Network.Name (sf data query -q `"SELECT Name FROM Network`")"
}

Write-Host "== Network members + search reindex (idempotent) ==" -ForegroundColor Cyan
& "$PSScriptRoot\ensure-storefront-network-members.ps1" -TargetOrg $TargetOrg -StoreName $StoreName -NetworkName $NetworkName -Config $cfg
& "$PSScriptRoot\request-commerce-search-reindex.ps1" -TargetOrg $TargetOrg -StoreName $StoreName -Config $cfg

Write-Host "== Diagnostics ==" -ForegroundColor Cyan
sf apex run --file project/scripts/diagnose-store.apex --target-org $TargetOrg

Write-Host ""
Write-Host "Automated path complete." -ForegroundColor Green
Write-Host "Payment gateway / Salesforce Payments remains a one-time Setup step per org." -ForegroundColor Yellow
