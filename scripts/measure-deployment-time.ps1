<#
.SYNOPSIS
    Measures deployment latency for Push-based vs GitOps deployments in the devops lab.
.EXAMPLE
    .\scripts\measure-deployment-time.ps1 -EndpointUrl "http://20.10.20.30" -ExpectedVersion "1.0.1"
#>
param (
    [Parameter(Mandatory = $true)]
    [string]$EndpointUrl,

    [Parameter(Mandatory = $true)]
    [string]$ExpectedVersion,

    [int]$MaxTimeoutSeconds = 600,
    [string]$OutputJsonPath = ""
)

Write-Host "=== Measuring Deployment Latency ===" -ForegroundColor Cyan
Write-Host "Endpoint:         $EndpointUrl"
Write-Host "Expected Version: $ExpectedVersion"

$stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
$timeout = (Get-Date).AddSeconds($MaxTimeoutSeconds)
$attempt = 0

while ((Get-Date) -lt $timeout) {
    $attempt++
    try {
        $response = Invoke-RestMethod -Uri "$EndpointUrl/version" -Method Get -TimeoutSec 3 -ErrorAction SilentlyContinue
        $currentVersion = $response.version

        if ($currentVersion -eq $ExpectedVersion) {
            $stopwatch.Stop()
            $elapsedSeconds = [math]::Round($stopwatch.Elapsed.TotalSeconds, 2)
            Write-Host "`nSUCCESS! Version '$ExpectedVersion' reached in $elapsedSeconds seconds (attempt $attempt)." -ForegroundColor Green

            if (-not [string]::IsNullOrWhiteSpace($OutputJsonPath)) {
                @{
                    status          = "success"
                    endpoint        = $EndpointUrl
                    expectedVersion = $ExpectedVersion
                    elapsedSeconds  = $elapsedSeconds
                    attempts        = $attempt
                    timestampUtc    = (Get-Date).ToUniversalTime().ToString("o")
                } | ConvertTo-Json | Set-Content -Path $OutputJsonPath -Encoding UTF8
            }
            exit 0
        } else {
            Write-Host "[$attempt] Current version: '$currentVersion' (waiting for '$ExpectedVersion')..." -ForegroundColor Yellow
        }
    } catch {
        Write-Host "[$attempt] Endpoint not responding yet..." -ForegroundColor DarkGray
    }

    Start-Sleep -Seconds 2
}

$stopwatch.Stop()
$elapsedSeconds = [math]::Round($stopwatch.Elapsed.TotalSeconds, 2)
Write-Host "`nTIMEOUT: Did not reach version '$ExpectedVersion' within $MaxTimeoutSeconds seconds." -ForegroundColor Red

if (-not [string]::IsNullOrWhiteSpace($OutputJsonPath)) {
    @{
        status          = "timeout"
        endpoint        = $EndpointUrl
        expectedVersion = $ExpectedVersion
        elapsedSeconds  = $elapsedSeconds
        attempts        = $attempt
        timestampUtc    = (Get-Date).ToUniversalTime().ToString("o")
    } | ConvertTo-Json | Set-Content -Path $OutputJsonPath -Encoding UTF8
}
exit 1
