# B2B org: deploy settings + Apex, assign PSL + CommerceAdmin, optional full store seed.
# Org alias: pass -TargetOrg, set project/config/sfdx-build.json (copy from templates/.../sfdx-build.example.json), or env SF_TARGET_ORG.
param(
    [string]$TargetOrg = ""
)

$ErrorActionPreference = "Stop"
. "$PSScriptRoot\Import-ProjectBuildConfig.ps1"
$repoRoot = Get-RepoRootFromTools -ToolsScriptRoot $PSScriptRoot
Set-Location $repoRoot

$cfg = Get-ProjectBuildConfig -RepoRoot $repoRoot
$TargetOrg = Resolve-TargetOrg -ParamOrg $TargetOrg -Config $cfg
if ([string]::IsNullOrWhiteSpace($TargetOrg)) {
    Write-Error "Set -TargetOrg, or create project/config/sfdx-build.json from templates/project/config/sfdx-build.example.json, or set env SF_TARGET_ORG."
}

$mdRel = $cfg.paths.metadataDefault
if ([string]::IsNullOrWhiteSpace($mdRel)) { $mdRel = "project/force-app/main/default" }
$mdRoot = Join-Path $repoRoot ($mdRel -replace '/', [IO.Path]::DirectorySeparatorChar)

sf org display --target-org $TargetOrg | Out-Null
if ($LASTEXITCODE -ne 0) {
    Write-Error "Org '$TargetOrg' is not authorized. Run: sf org login web --alias $TargetOrg"
}

Write-Host "== Deploying Commerce + Communities + Order settings ==" -ForegroundColor Cyan
sf project deploy start --source-dir (Join-Path $mdRoot "settings") --target-org $TargetOrg --test-level NoTestRun --wait 10
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "== Deploying Contact page layout (Experience actions first on action bar) ==" -ForegroundColor Cyan
sf project deploy start --source-dir (Join-Path $mdRoot "layouts") --target-org $TargetOrg --test-level NoTestRun --wait 10
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "== Deploying permission sets (B2B store setup internal admin) ==" -ForegroundColor Cyan
sf project deploy start --source-dir (Join-Path $mdRoot "permissionsets") --target-org $TargetOrg --test-level NoTestRun --wait 10
if ($LASTEXITCODE -ne 0) {
    Write-Warning "Permission set deploy failed — you can skip if not using repo metadata for permsets."
}

Write-Host "== Deploying Remote Site (same-org Commerce Management API) + Apex classes ==" -ForegroundColor Cyan
sf project deploy start `
    --source-dir (Join-Path $mdRoot "remoteSiteSettings") `
    --source-dir (Join-Path $mdRoot "classes") `
    --target-org $TargetOrg `
    --test-level NoTestRun --wait 10
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "== CEO User Role for current user (Activity 1 / Community user creation) ==" -ForegroundColor Cyan
sf apex run --file project/scripts/ensure-admin-ceo-role.apex --target-org $TargetOrg
if ($LASTEXITCODE -ne 0) {
    Write-Warning "CEO role assign failed — create **CEO** role in Setup → Users → Roles and rerun this script."
}

Write-Host "== Assigning B2B Commerce PSL (current user) ==" -ForegroundColor Cyan
sf apex run --file project/scripts/assign-b2b-psl.apex --target-org $TargetOrg
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "== Assigning CommerceAdmin permission set ==" -ForegroundColor Cyan
sf org assign permset --name CommerceAdmin --target-org $TargetOrg
if ($LASTEXITCODE -ne 0) {
    Write-Warning "CommerceAdmin assign failed (permission set may be named differently in this org). Assign manually in Setup if needed."
}

Write-Host "== Assigning B2B_Store_Setup_Internal_Admin (Manage External Users / Experience admin) ==" -ForegroundColor Cyan
sf org assign permset --name B2B_Store_Setup_Internal_Admin --target-org $TargetOrg
if ($LASTEXITCODE -ne 0) {
    Write-Warning "B2B_Store_Setup_Internal_Admin assign failed — deploy permissionsets/ first or assign Manage External Users manually. See project/docs/experience-cloud-administration-members.md"
}

Write-Host "== Experience site Members (NetworkMemberGroup), if WebStore exists ==" -ForegroundColor Cyan
& "$PSScriptRoot\ensure-storefront-network-members.ps1" -TargetOrg $TargetOrg -Config $cfg
if ($LASTEXITCODE -ne 0) {
    Write-Warning "ensure-storefront-network-members failed — run tools/ensure-storefront-network-members.ps1 after the store is linked."
}

Write-Host "== Commerce Search index rebuild request, if WebStore exists (products on storefront) ==" -ForegroundColor Cyan
& "$PSScriptRoot\request-commerce-search-reindex.ps1" -TargetOrg $TargetOrg -Config $cfg
if ($LASTEXITCODE -ne 0) {
    Write-Warning "request-commerce-search-reindex failed — run tools/request-commerce-search-reindex.ps1 after catalog changes."
}

Write-Host "== Checkout: legacy CartShippingCharges wiring (newest WebStore) ==" -ForegroundColor Cyan
sf apex run --file project/scripts/ensure-checkout-integrations.apex --target-org $TargetOrg
if ($LASTEXITCODE -ne 0) {
    Write-Warning "ensure-checkout-integrations failed — run after WebStore exists; see docs/B2B-COMMERCE-GLOBAL-SETUP.md §1."
}

Write-Host "== Shipping: register Cart Calculate extension (map may wait until store exists) ==" -ForegroundColor Cyan
& "$PSScriptRoot\register-shipping-cart-extension.ps1" -TargetOrg $TargetOrg -AllowMapFailure -Config $cfg
if ($LASTEXITCODE -ne 0) {
    Write-Warning "register-shipping-cart-extension failed — see tools/register-shipping-cart-extension.ps1"
}

Write-Host ""
Write-Host "Done. Manual steps if deploy did not set all Order flags:" -ForegroundColor Yellow
Write-Host "  Setup -> Sales -> Order Settings -> Enable Optional Price Books for Orders -> Save"
Write-Host "Then either:" -ForegroundColor Yellow
Write-Host "  A) Commerce Setup Assistant: New store -> B2B Commerce (LWR)"
Write-Host "  B) sf apex run --file project/scripts/create-store-complete.apex --target-org $TargetOrg"
Write-Host "  C) If store already exists: sf apex run --file project/scripts/provision-demo-buyer-for-store.apex --target-org $TargetOrg"
Write-Host ""
