# Dot-source from tools/*.ps1 — resolves build targets from project/config/sfdx-build.json
# Copy templates/project/config/sfdx-build.example.json → project/config/sfdx-build.json and fill in.

function Get-RepoRootFromTools {
    param([string]$ToolsScriptRoot = $PSScriptRoot)
    return (Resolve-Path (Join-Path $ToolsScriptRoot "..")).Path
}

function Get-ProjectBuildConfig {
    param(
        [string]$RepoRoot = (Get-RepoRootFromTools)
    )
    $cfgPath = Join-Path $RepoRoot "project\config\sfdx-build.json"
    $base = [ordered]@{
        targetOrgAlias          = ""
        paths                   = @{
            packageRoot      = "project/force-app"
            metadataDefault  = "project/force-app/main/default"
        }
        store                   = @{
            webStoreName = ""
            networkName  = ""
        }
        shippingCartCalculator  = @{
            registeredExtensionName = ""
            apexClassName           = ""
            description             = ""
        }
    }
    if (-not (Test-Path $cfgPath)) {
        return [pscustomobject]$base
    }
    $j = Get-Content -LiteralPath $cfgPath -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($j.targetOrgAlias) { $base.targetOrgAlias = [string]$j.targetOrgAlias }
    if ($j.paths) {
        if ($j.paths.packageRoot) { $base.paths.packageRoot = [string]$j.paths.packageRoot }
        if ($j.paths.metadataDefault) { $base.paths.metadataDefault = [string]$j.paths.metadataDefault }
    }
    if ($j.store) {
        if ($j.store.webStoreName) { $base.store.webStoreName = [string]$j.store.webStoreName }
        if ($j.store.networkName) { $base.store.networkName = [string]$j.store.networkName }
    }
    if ($j.shippingCartCalculator) {
        $sc = $j.shippingCartCalculator
        if ($sc.registeredExtensionName) { $base.shippingCartCalculator.registeredExtensionName = [string]$sc.registeredExtensionName }
        if ($sc.apexClassName) { $base.shippingCartCalculator.apexClassName = [string]$sc.apexClassName }
        if ($sc.description) { $base.shippingCartCalculator.description = [string]$sc.description }
    }
    return [pscustomobject]$base
}

function Resolve-TargetOrg {
    param(
        [string]$ParamOrg,
        [object]$Config
    )
    $o = $ParamOrg
    if ([string]::IsNullOrWhiteSpace($o) -and $Config.targetOrgAlias) {
        $o = [string]$Config.targetOrgAlias
    }
    if ([string]::IsNullOrWhiteSpace($o)) {
        $envAlias = [Environment]::GetEnvironmentVariable("SF_TARGET_ORG", "Process")
        if (-not [string]::IsNullOrWhiteSpace($envAlias)) { $o = $envAlias }
    }
    return $o
}
