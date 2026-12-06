<#
.SYNOPSIS
    Experiment 2 (Master's Thesis): Configuration Drift Detection & Mitigation.
.DESCRIPTION
    1. Scales deployment replicas to 0 (simulating service outage / unauthorized scaling).
    2. Patches a ConfigMap value directly via kubectl (simulating live configuration tampering).
    3. Observes behavior: ArgoCD Self-Healing (GitOps) vs. unmitigated drift (Push-based).
    4. Optionally exports a Markdown report and restores the Push-based deployment afterwards.
#>
param (
    [string]$ReportPath = "",
    [switch]$RestorePushAfterTest,
    [int]$GitOpsTimeoutSeconds = 120,
    [int]$PushObserveSeconds = 15
)

$ErrorActionPreference = "Stop"

Write-Host "==========================================================================" -ForegroundColor Cyan
Write-Host " EXPERIMENT 2: CONFIGURATION DRIFT DETECTION & MITIGATION (GITOPS VS PUSH)" -ForegroundColor Cyan
Write-Host "==========================================================================" -ForegroundColor Cyan

Write-Host "`n>>> [1/2] GITOPS (ArgoCD): Inducing unauthorized configuration drift..." -ForegroundColor Yellow
kubectl scale deployment sample-app-gitops --replicas=0 -n app-gitops | Out-Null
kubectl patch configmap sample-app-config -n app-gitops --type merge -p '{"data":{"APP_ENVIRONMENT":"HACKED_UNAUTHORIZED_ENV"}}' | Out-Null

$gitopsWatch = [System.Diagnostics.Stopwatch]::StartNew()
$selfHealed = $false
$gitopsHealSeconds = $null
$finalGitOpsReplicas = ""
$finalGitOpsEnv = ""

Write-Host "Monitoring ArgoCD reconciliation (expecting restore to 2 replicas and 'gitops-lab')..." -ForegroundColor Cyan
while ($gitopsWatch.Elapsed.TotalSeconds -lt $GitOpsTimeoutSeconds) {
    $finalGitOpsReplicas = (kubectl get deployment sample-app-gitops -n app-gitops -o jsonpath='{.spec.replicas}')
    $finalGitOpsEnv = (kubectl get configmap sample-app-config -n app-gitops -o jsonpath='{.data.APP_ENVIRONMENT}')
    $elapsed = [math]::Round($gitopsWatch.Elapsed.TotalSeconds, 1)

    Write-Host "  [T+${elapsed}s] spec.replicas: $finalGitOpsReplicas | ConfigMap: $finalGitOpsEnv"

    if ($finalGitOpsReplicas -eq "2" -and $finalGitOpsEnv -eq "gitops-lab") {
        $gitopsWatch.Stop()
        $gitopsHealSeconds = [math]::Round($gitopsWatch.Elapsed.TotalSeconds, 2)
        Write-Host "`n[GITOPS SUCCESS] ArgoCD detected drift and self-healed in ${gitopsHealSeconds}s!" -ForegroundColor Green
        $selfHealed = $true
        break
    }
    Start-Sleep -Seconds 2
}

if (-not $selfHealed) {
    $gitopsWatch.Stop()
    Write-Host "`n[WARNING] ArgoCD did not remediate drift within ${GitOpsTimeoutSeconds}s (verify selfHeal is enabled)." -ForegroundColor Yellow
}

Write-Host "`n>>> [2/2] PUSH-BASED: Inducing unauthorized configuration drift..." -ForegroundColor Yellow
kubectl scale deployment sample-app-push --replicas=0 -n app-push | Out-Null
kubectl patch configmap sample-app-config -n app-push --type merge -p '{"data":{"APP_ENVIRONMENT":"HACKED_UNAUTHORIZED_ENV"}}' | Out-Null

Write-Host "Waiting $PushObserveSeconds seconds to observe cluster behavior..." -ForegroundColor Cyan
Start-Sleep -Seconds $PushObserveSeconds

$pushReplicas = (kubectl get deployment sample-app-push -n app-push -o jsonpath='{.spec.replicas}')
$pushEnvVal = (kubectl get configmap sample-app-config -n app-push -o jsonpath='{.data.APP_ENVIRONMENT}')
$pushDriftPersisted = ($pushReplicas -eq "0" -and $pushEnvVal -eq "HACKED_UNAUTHORIZED_ENV")

Write-Host "  [Push Final State] spec.replicas: $pushReplicas | ConfigMap: $pushEnvVal"

if ($pushDriftPersisted) {
    Write-Host "`n[PUSH RESULT] Push-based model has NO drift detection or self-healing!" -ForegroundColor Red
    Write-Host "Unauthorized changes (0 replicas outage) remain active indefinitely until next CI push." -ForegroundColor Red
}

if ($RestorePushAfterTest -and $pushDriftPersisted) {
    Write-Host "`nRestoring 'app-push' deployment after experiment..." -ForegroundColor Gray
    kubectl scale deployment sample-app-push --replicas=2 -n app-push | Out-Null
    kubectl patch configmap sample-app-config -n app-push --type merge -p '{"data":{"APP_ENVIRONMENT":"push-lab"}}' | Out-Null
    kubectl rollout status deployment/sample-app-push -n app-push --timeout=120s | Out-Null
}

if (-not [string]::IsNullOrWhiteSpace($ReportPath)) {
    $gitopsStatus = if ($selfHealed) { "Self-Healed in **${gitopsHealSeconds}s**" } else { "Not healed within ${GitOpsTimeoutSeconds}s" }
    $pushStatus = if ($pushDriftPersisted) { "Unmitigated (Drift persisted after ${PushObserveSeconds}s)" } else { "Changed ($pushReplicas / $pushEnvVal)" }

    $report = @"
### Experiment 2: Configuration Drift & Self-Healing Report

- **Timestamp (UTC):** $((Get-Date).ToUniversalTime().ToString("yyyy-MM-dd HH:mm:ss"))
- **Injected Drift:** Scaled deployment to ``0`` replicas + patched ``APP_ENVIRONMENT`` to ``HACKED_UNAUTHORIZED_ENV``

| Model | Replicas After Test | ConfigMap After Test | Result |
| :--- | :---: | :--- | :--- |
| **GitOps (ArgoCD)** | ``$finalGitOpsReplicas`` | ``$finalGitOpsEnv`` | $gitopsStatus |
| **Push-based (CI/CD)** | ``$pushReplicas`` | ``$pushEnvVal`` | $pushStatus |
"@
    $report | Set-Content -Path $ReportPath -Encoding UTF8
}
