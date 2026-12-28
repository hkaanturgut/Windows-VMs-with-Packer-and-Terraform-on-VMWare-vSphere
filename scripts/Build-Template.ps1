<#
.SYNOPSIS
  Builds the Windows Server 2025 template on one vCenter, or on all of them.
.EXAMPLE
  .\scripts\Build-Template.ps1 -VCenter vcenter01 -ValidateOnly
.EXAMPLE
  .\scripts\Build-Template.ps1 -VCenter all
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [ValidatePattern('^[A-Za-z0-9_-]+$')] [string] $VCenter,
    # Check the files and settings without contacting Azure or building anything.
    [switch] $ValidateOnly,
    # Delete and replace an existing template of the same name.
    [switch] $ReplaceTemplate
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$template = Join-Path $root 'packer-vsphere/windows/windows2025.pkr.hcl'
$azure = Get-Content (Join-Path $root 'azure.json') -Raw | ConvertFrom-Json
$secretKeys = 'vsphere_user', 'vsphere_password', 'windows_admin_password', 'windows_product_key'

function Invoke-Packer([string[]] $Arguments) {
    & packer @Arguments | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "packer $($Arguments[0]) failed with exit code $LASTEXITCODE" }
}

# Reads <name>.json from the secrets container straight into memory, using the current 'az login'.
function Get-VCenterSecret([string] $Name) {
    $token = az account get-access-token --resource https://storage.azure.com/ --query accessToken -o tsv
    if ($LASTEXITCODE -ne 0) { throw "Not signed in to Azure. Run 'az login' first." }
    $uri = "https://$($azure.storage_account_name).blob.core.windows.net/$($azure.secrets_container)/$Name.json"
    $response = Invoke-WebRequest -Uri $uri -UseBasicParsing -Headers @{
        Authorization = "Bearer $token"; 'x-ms-version' = '2021-08-06'
    }
    $text = $response.Content
    if ($text -is [byte[]]) { $text = [Text.Encoding]::UTF8.GetString($text) }
    $secret = $text.TrimStart([char]0xFEFF) | ConvertFrom-Json
    foreach ($key in 'vsphere_user', 'vsphere_password', 'windows_admin_password') {
        if (-not $secret.$key) { throw "Secret blob $Name.json has no '$key' value" }
    }
    $secret
}

function Build-One([string] $Name) {
    $settings = Join-Path $root "vcenters/$Name.json"
    if (-not (Test-Path $settings)) { throw "No settings file: $settings" }
    try {
        if ($ValidateOnly) {
            # Validation needs values but does not log in anywhere.
            $secret = [pscustomobject]@{ vsphere_user = 'x'; vsphere_password = 'x'; windows_admin_password = 'x' }
        } else {
            $secret = Get-VCenterSecret $Name
        }
        foreach ($key in $secretKeys) {
            if ($secret.$key) { Set-Item "Env:PKR_VAR_$key" $secret.$key }
        }
        if ($ValidateOnly) {
            Invoke-Packer @('validate', "-var-file=$settings", $template)
        } else {
            $packerArgs = @('build')
            if ($ReplaceTemplate) { $packerArgs += '-force' }
            Invoke-Packer ($packerArgs + @("-var-file=$settings", $template))
        }
    } finally {
        foreach ($key in $secretKeys) { [Environment]::SetEnvironmentVariable("PKR_VAR_$key", $null) }
    }
}

$names = @($VCenter)
if ($VCenter -eq 'all') {
    $names = @(Get-ChildItem (Join-Path $root 'vcenters') -Filter *.json |
        Where-Object BaseName -ne 'example' | ForEach-Object BaseName)
    if (-not $names) { throw 'No settings files in vcenters/ (example.json is ignored).' }
}

Invoke-Packer @('init', $template)

# Keep going if one vCenter fails, then report every failure at the end.
$failed = @()
foreach ($name in $names) {
    Write-Host "=== $name ==="
    try { Build-One $name }
    catch { Write-Warning "$name : $_"; $failed += $name }
}
if ($failed) { Write-Host "FAILED: $($failed -join ', ')"; exit 1 }
Write-Host "Succeeded: $($names -join ', ')"
