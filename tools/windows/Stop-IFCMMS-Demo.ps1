# ASCII-only script for compatibility with Windows PowerShell 5.1.
$ErrorActionPreference = 'Stop'
$pidFile = Join-Path $env:LOCALAPPDATA 'IFCMMS\api.pid'

if (-not (Test-Path $pidFile)) {
    Write-Host 'No running local IFCMMS API is recorded.'
    exit 0
}

$apiProcessId = 0
[int]::TryParse((Get-Content $pidFile -Raw).Trim(), [ref]$apiProcessId) | Out-Null
if ($apiProcessId -gt 0) {
    $process = Get-Process -Id $apiProcessId -ErrorAction SilentlyContinue
    if ($process -and $process.ProcessName -eq 'IndustrialFacilities.Api') {
        Stop-Process -Id $apiProcessId -Force
        Write-Host 'Local IFCMMS API service stopped.' -ForegroundColor Green
    }
}
Remove-Item $pidFile -Force -ErrorAction SilentlyContinue
