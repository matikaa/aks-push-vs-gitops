<#
.SYNOPSIS
    One-time bootstrap of Azure resources for Terraform Remote State.
.DESCRIPTION
    Verifies Azure login, registers required Azure Resource Providers, creates an isolated
    Resource Group, a Storage Account (with blob versioning and TLS 1.2), and a private 'tfstate'
    blob container. Outputs the exact configuration block for terraform/backend.tf.
.EXAMPLE
    .\scripts\bootstrap-backend.ps1
.EXAMPLE
    .\scripts\bootstrap-backend.ps1 -StorageAccountName "stdevopsmk01" -Location "swedencentral"
#>
param (
    [string]$Location = "swedencentral",
    [string]$ResourceGroupName = "rg-devops-tfstate",
    [string]$StorageAccountName = "",
    [string]$ContainerName = "tfstate"
)

$ErrorActionPreference = "Stop"

function Assert-AzSuccess {
    param([string]$StepName)
    if ($LASTEXITCODE -ne 0) {
        throw "Failed during step: $StepName (exit code: $LASTEXITCODE)"
    }
}

function Invoke-AzSilent {
    param([scriptblock]$Command)
    $prevPref = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        & $Command 2>$null
    } finally {
        $ErrorActionPreference = $prevPref
    }
}

Invoke-AzSilent { az account show --output none }
if ($LASTEXITCODE -ne 0) {
    throw "Not logged into Azure CLI. Run 'az login' first."
}

if ([string]::IsNullOrWhiteSpace($StorageAccountName)) {
    $suffix = ([guid]::NewGuid().ToString("N")).Substring(0, 8)
    $StorageAccountName = "stdevops$suffix"
}

if ($StorageAccountName -notmatch '^[a-z0-9]{3,24}$') {
    throw "Invalid Storage Account name '$StorageAccountName'. Only lowercase letters and digits are allowed (3-24 characters)."
}

Write-Host "=== Bootstrap Terraform Remote State ===" -ForegroundColor Cyan
Write-Host "Region:          $Location"
Write-Host "Resource Group:  $ResourceGroupName"
Write-Host "Storage Account: $StorageAccountName"
Write-Host "Container:       $ContainerName`n"

Write-Host "[1/5] Ensuring required Azure resource providers are registered..." -ForegroundColor Yellow
$providers = @("Microsoft.Storage", "Microsoft.Network", "Microsoft.ContainerRegistry", "Microsoft.ContainerService")
foreach ($ns in $providers) {
    $state = Invoke-AzSilent { az provider show --namespace $ns --query registrationState -o tsv }
    if ($state -ne "Registered") {
        Write-Host "  Registering $ns..." -ForegroundColor Gray
        if ($ns -eq "Microsoft.Storage") {
            az provider register --namespace $ns --wait --output none
        } else {
            az provider register --namespace $ns --output none
        }
        Assert-AzSuccess "az provider register $ns"
    }
}

$rgExists = az group exists --name $ResourceGroupName
Assert-AzSuccess "az group exists"
if ($rgExists -eq "true") {
    $existingRgLocation = az group show --name $ResourceGroupName --query location -o tsv
    Assert-AzSuccess "az group show"
    if ($existingRgLocation -ne $Location) {
        throw "Resource Group '$ResourceGroupName' already exists in '$existingRgLocation' (expected '$Location'). Delete it with 'az group delete --name $ResourceGroupName --yes' or pass -Location '$existingRgLocation'."
    }
}

Write-Host "[2/5] Creating Resource Group '$ResourceGroupName'..." -ForegroundColor Yellow
az group create --name $ResourceGroupName --location $Location --output none
Assert-AzSuccess "az group create"

Write-Host "[3/5] Creating Storage Account '$StorageAccountName'..." -ForegroundColor Yellow
az storage account create `
    --name $StorageAccountName `
    --resource-group $ResourceGroupName `
    --location $Location `
    --sku Standard_LRS `
    --min-tls-version TLS1_2 `
    --allow-blob-public-access false `
    --output none
Assert-AzSuccess "az storage account create"

Write-Host "[4/5] Enabling blob versioning (state recovery protection)..." -ForegroundColor Yellow
az storage account blob-service-properties update `
    --account-name $StorageAccountName `
    --resource-group $ResourceGroupName `
    --enable-versioning true `
    --output none
Assert-AzSuccess "az storage account blob-service-properties update"

Write-Host "[5/5] Creating private blob container '$ContainerName'..." -ForegroundColor Yellow
$accountKey = az storage account keys list `
    --resource-group $ResourceGroupName `
    --account-name $StorageAccountName `
    --query "[0].value" -o tsv
Assert-AzSuccess "az storage account keys list"

az storage container create `
    --name $ContainerName `
    --account-name $StorageAccountName `
    --account-key $accountKey `
    --output none
Assert-AzSuccess "az storage container create"

Write-Host "`n[SUCCESS] Terraform remote state backend is ready!" -ForegroundColor Green
Write-Host "Paste the following block into terraform/backend.tf:`n" -ForegroundColor Cyan

@"
terraform {
  backend "azurerm" {
    resource_group_name  = "$ResourceGroupName"
    storage_account_name = "$StorageAccountName"
    container_name       = "$ContainerName"
    key                  = "devops-lab.tfstate"
  }
}
"@
