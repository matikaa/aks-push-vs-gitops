<#
.SYNOPSIS
    Configures passwordless GitHub Actions authentication to Azure via OIDC (Workload Identity Federation).
.DESCRIPTION
    Creates (or reuses) a Microsoft Entra ID App Registration and Service Principal,
    assigns the specified RBAC role on the active subscription, and creates or updates Federated Credentials
    for the main branch, 'production' environment (approval gate), and pull requests.
    Supports both standard and GitHub immutable OIDC subjects (owner@id/repo@id).
.EXAMPLE
    .\scripts\bootstrap-oidc.ps1 -GitHubUser "matikaa"
.EXAMPLE
    .\scripts\bootstrap-oidc.ps1 -GitHubUser "matikaa" -GitHubUserId "94419693" -GitHubRepoId "1464348833"
#>
param (
    [Parameter(Mandatory = $true, HelpMessage = "GitHub username or organization owning the repository")]
    [string]$GitHubUser,

    [string]$GitHubRepo = "aks-push-vs-gitops",
    [string]$GitHubUserId = "",
    [string]$GitHubRepoId = "",
    [string]$AppDisplayName = "sp-github-devops-lab",
    [string]$Role = "Owner"
)

$ErrorActionPreference = "Stop"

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

function Assert-AzSuccess {
    param([string]$StepName)
    if ($LASTEXITCODE -ne 0) {
        throw "Failed during step: $StepName (exit code: $LASTEXITCODE)"
    }
}

Invoke-AzSilent { az account show --output none }
if ($LASTEXITCODE -ne 0) {
    throw "Not logged into Azure CLI. Run 'az login' first."
}

if ([string]::IsNullOrWhiteSpace($GitHubUserId) -or [string]::IsNullOrWhiteSpace($GitHubRepoId)) {
    try {
        $repoInfo = Invoke-RestMethod -Uri "https://api.github.com/repos/$GitHubUser/$GitHubRepo" -Method Get -TimeoutSec 5
        if ($repoInfo.id -and $repoInfo.owner.id) {
            $GitHubUserId = "$($repoInfo.owner.id)"
            $GitHubRepoId = "$($repoInfo.id)"
        }
    } catch {
        Write-Host "Could not query GitHub API automatically (private repo or offline). Using standard subject format." -ForegroundColor DarkYellow
    }
}

$repoIdentifier = if (-not [string]::IsNullOrWhiteSpace($GitHubUserId) -and -not [string]::IsNullOrWhiteSpace($GitHubRepoId)) {
    "${GitHubUser}@${GitHubUserId}/${GitHubRepo}@${GitHubRepoId}"
} else {
    "${GitHubUser}/${GitHubRepo}"
}

$subId = az account show --query id -o tsv
Assert-AzSuccess "az account show (id)"
$tenantId = az account show --query tenantId -o tsv
Assert-AzSuccess "az account show (tenantId)"

Write-Host "=== Bootstrap GitHub Actions OIDC Federation ===" -ForegroundColor Cyan
Write-Host "GitHub Subject:  repo:$repoIdentifier"
Write-Host "Subscription ID: $subId"
Write-Host "App Name:        $AppDisplayName`n"

Write-Host "[1/4] Ensuring Entra ID App Registration '$AppDisplayName' exists..." -ForegroundColor Yellow
$appId = az ad app list --display-name $AppDisplayName --query "[0].appId" -o tsv
Assert-AzSuccess "az ad app list"

if ([string]::IsNullOrWhiteSpace($appId)) {
    $appId = az ad app create --display-name $AppDisplayName --query appId -o tsv
    Assert-AzSuccess "az ad app create"
    Write-Host "  Created App Registration: $appId" -ForegroundColor Gray
} else {
    Write-Host "  Reusing existing App Registration: $appId" -ForegroundColor Gray
}

$appObjId = az ad app show --id $appId --query id -o tsv
Assert-AzSuccess "az ad app show"

Write-Host "[2/4] Ensuring Service Principal exists..." -ForegroundColor Yellow
$spId = Invoke-AzSilent { az ad sp show --id $appId --query id -o tsv }
if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($spId)) {
    az ad sp create --id $appId --output none
    Assert-AzSuccess "az ad sp create"
    Write-Host "  Waiting 10s for Entra ID propagation..." -ForegroundColor Gray
    Start-Sleep -Seconds 10
} else {
    Write-Host "  Service Principal already exists." -ForegroundColor Gray
}

Write-Host "[3/4] Ensuring '$Role' role assignment on subscription..." -ForegroundColor Yellow
$existingRole = az role assignment list `
    --assignee $appId `
    --role $Role `
    --scope "/subscriptions/$subId" `
    --query "[0].id" -o tsv
Assert-AzSuccess "az role assignment list"

if ([string]::IsNullOrWhiteSpace($existingRole)) {
    az role assignment create `
        --assignee $appId `
        --role $Role `
        --scope "/subscriptions/$subId" `
        --output none
    Assert-AzSuccess "az role assignment create"
} else {
    Write-Host "  Role '$Role' already assigned." -ForegroundColor Gray
}

Write-Host "[4/4] Configuring GitHub OIDC Federated Credentials..." -ForegroundColor Yellow
$existingCredsJson = az ad app federated-credential list --id $appObjId -o json
Assert-AzSuccess "az ad app federated-credential list"
$existingCreds = @{}
foreach ($cred in ($existingCredsJson | ConvertFrom-Json)) {
    $existingCreds[$cred.name] = $cred.subject
}

$subjects = @(
    @{ name = "gh-main-branch";  subject = "repo:${repoIdentifier}:ref:refs/heads/main" },
    @{ name = "gh-prod-env";     subject = "repo:${repoIdentifier}:environment:production" },
    @{ name = "gh-pull-request"; subject = "repo:${repoIdentifier}:pull_request" }
)

foreach ($item in $subjects) {
    $credFile = Join-Path $env:TEMP "$($item.name).json"
    @{
        name      = $item.name
        issuer    = "https://token.actions.githubusercontent.com"
        subject   = $item.subject
        audiences = @("api://AzureADTokenExchange")
    } | ConvertTo-Json | Set-Content -Path $credFile -Encoding ASCII

    try {
        if ($existingCreds.ContainsKey($item.name)) {
            if ($existingCreds[$item.name] -eq $item.subject) {
                Write-Host "  Credential '$($item.name)' already up to date, skipping." -ForegroundColor Gray
            } else {
                az ad app federated-credential update `
                    --id $appObjId `
                    --federated-credential-id $item.name `
                    --parameters "@$credFile" `
                    --output none
                Assert-AzSuccess "az ad app federated-credential update ($($item.name))"
                Write-Host "  Updated credential '$($item.name)' -> $($item.subject)." -ForegroundColor Green
            }
        } else {
            az ad app federated-credential create `
                --id $appObjId `
                --parameters "@$credFile" `
                --output none
            Assert-AzSuccess "az ad app federated-credential create ($($item.name))"
            Write-Host "  Added credential '$($item.name)' ($($item.subject))." -ForegroundColor Gray
        }
    } finally {
        if (Test-Path $credFile) {
            Remove-Item $credFile -Force
        }
    }
}

Write-Host "`n[SUCCESS] OIDC federation is ready! Add these to GitHub Repository Secrets:" -ForegroundColor Green
Write-Host "AZURE_CLIENT_ID       = $appId" -ForegroundColor Cyan
Write-Host "AZURE_TENANT_ID       = $tenantId" -ForegroundColor Cyan
Write-Host "AZURE_SUBSCRIPTION_ID = $subId" -ForegroundColor Cyan
