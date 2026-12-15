# ASCII-only script for compatibility with Windows PowerShell 5.1.
$ErrorActionPreference = 'Stop'
$localData = Join-Path $env:LOCALAPPDATA 'IFCMMS'
$pidFile = Join-Path $localData 'api.pid'
$demoPgData = Join-Path $localData 'postgres-data'
$demoPgMarker = Join-Path $localData 'postgres-started-by-demo.txt'

if (Test-Path $pidFile) {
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
}
else {
    Write-Host 'No running local IFCMMS API is recorded.'
}

# Stop only the private PostgreSQL cluster started by this demo launcher.
if ((Test-Path $demoPgMarker) -and (Test-Path (Join-Path $demoPgData 'PG_VERSION'))) {
    $pgCandidates = @(
        (Join-Path $env:USERPROFILE 'pgsql-portable-18.7\pgsql\bin'),
        (Join-Path $env:USERPROFILE 'Downloads\pgsql-portable-18.7\pgsql\bin')
    )
    $pgCtl = $null
    foreach ($candidate in $pgCandidates) {
        $candidateCtl = Join-Path $candidate 'pg_ctl.exe'
        if (Test-Path $candidateCtl) { $pgCtl = $candidateCtl; break }
    }
    if ($pgCtl) {
        & $pgCtl stop -D $demoPgData -m fast -w -t 30
        if ($LASTEXITCODE -eq 0) {
            Write-Host 'Private IFCMMS demo database server stopped. Demo data was kept.' -ForegroundColor Green
            Remove-Item $demoPgMarker -Force -ErrorAction SilentlyContinue
        }
        else {
            Write-Host 'The private IFCMMS database server could not be stopped. The ownership marker was kept so this can be retried.' -ForegroundColor Yellow
        }
    }
    else {
        Write-Host 'PostgreSQL tools were not found; the private database server was not stopped.' -ForegroundColor Yellow
    }
}
