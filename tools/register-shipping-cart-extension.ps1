# Registers Commerce_Domain_Shipping_CartCalculator and maps it to the WebStore.
# Values: parameters override project/config/sfdx-build.json (copy from templates/project/config/sfdx-build.example.json).
# Commerce CLI uses -u (not --target-org) for extension commands.
param(
    [string]$TargetOrg = "",
    [string]$StoreName = "",
    [string]$RegisteredExtensionName = "",
    [string]$ExtensionPointName = "Commerce_Domain_Shipping_CartCalculator",
    [string]$ApexClassName = "",
    [string]$Description = "",
    [switch]$AllowMapFailure,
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
$sc = $Config.shippingCartCalculator
if ([string]::IsNullOrWhiteSpace($RegisteredExtensionName) -and $sc.registeredExtensionName) {
    $RegisteredExtensionName = [string]$sc.registeredExtensionName
}
if ([string]::IsNullOrWhiteSpace($ApexClassName) -and $sc.apexClassName) {
    $ApexClassName = [string]$sc.apexClassName
}
if ([string]::IsNullOrWhiteSpace($Description) -and $sc.description) {
    $Description = [string]$sc.description
}
if ([string]::IsNullOrWhiteSpace($Description)) {
    $Description = "B2B shipping cart calculator"
}

if ([string]::IsNullOrWhiteSpace($StoreName)) {
    Write-Error "Set -StoreName or store.webStoreName in sfdx-build.json"
}
if ([string]::IsNullOrWhiteSpace($RegisteredExtensionName) -or [string]::IsNullOrWhiteSpace($ApexClassName)) {
    Write-Error "Set shippingCartCalculator.registeredExtensionName and apexClassName in project/config/sfdx-build.json (see templates/project/config/sfdx-build.example.json)"
}

sf org display --target-org $TargetOrg | Out-Null
if ($LASTEXITCODE -ne 0) {
    Write-Error "Org '$TargetOrg' is not authorized."
}

Write-Host "== Commerce extension register: $RegisteredExtensionName -> $ApexClassName ==" -ForegroundColor Cyan
sf commerce extension register `
    -r $RegisteredExtensionName `
    -e $ExtensionPointName `
    -a $ApexClassName `
    -d $Description `
    -u $TargetOrg 2>&1 | Out-Host

if ($LASTEXITCODE -ne 0) {
    Write-Warning "Register exited $LASTEXITCODE (often already registered). Continuing to map."
}

Write-Host "== Commerce extension map -> store '$StoreName' ==" -ForegroundColor Cyan
sf commerce extension map -r $RegisteredExtensionName -n $StoreName -u $TargetOrg 2>&1 | Out-Host

if ($LASTEXITCODE -ne 0) {
    if ($AllowMapFailure) {
        Write-Warning "Map failed (WebStore may not exist yet). After seed, rerun:`n  .\tools\register-shipping-cart-extension.ps1 -TargetOrg $TargetOrg -StoreName '$StoreName'"
        exit 0
    }
    exit $LASTEXITCODE
}

Write-Host "Shipping Cart & Checkout extension registered and mapped." -ForegroundColor Green
exit 0
