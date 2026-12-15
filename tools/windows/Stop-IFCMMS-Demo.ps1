$ErrorActionPreference = 'Stop'
$pidFile = Join-Path $env:LOCALAPPDATA 'IFCMMS\api.pid'

if (-not (Test-Path $pidFile)) {
    Write-Host 'سرویس محلی در حال اجرا ثبت نشده است.'
    exit 0
}

$apiProcessId = 0
[int]::TryParse((Get-Content $pidFile -Raw).Trim(), [ref]$apiProcessId) | Out-Null
if ($apiProcessId -gt 0) {
    $process = Get-Process -Id $apiProcessId -ErrorAction SilentlyContinue
    if ($process -and $process.ProcessName -eq 'IndustrialFacilities.Api') {
        Stop-Process -Id $apiProcessId -Force
        Write-Host 'سرویس API محلی متوقف شد.' -ForegroundColor Green
    }
}
Remove-Item $pidFile -Force -ErrorAction SilentlyContinue
