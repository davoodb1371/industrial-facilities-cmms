# ASCII-only script for compatibility with Windows PowerShell 5.1.
$ErrorActionPreference = 'Stop'

$root = $PSScriptRoot
$apiExe = Join-Path $root 'api\IndustrialFacilities.Api.exe'
$clientExe = Join-Path $root 'industrial_facilities_cmms.exe'
$apiPort = 5080
$apiUrl = "http://127.0.0.1:$apiPort"
$dbPort = 5433
$dbName = 'ifcmms_dev'
$dbUser = 'ifcmms'
$dbPassword = if ($env:IFCMMS_DB_PASSWORD) { $env:IFCMMS_DB_PASSWORD } else { 'ifcmms_test_password' }
$localData = Join-Path $env:LOCALAPPDATA 'IFCMMS'
$logs = Join-Path $localData 'logs'
$pidFile = Join-Path $localData 'api.pid'
$demoPgData = Join-Path $localData 'postgres-data'
$demoPgMarker = Join-Path $localData 'postgres-started-by-demo.txt'

New-Item -ItemType Directory -Force -Path $localData, $logs | Out-Null

if (-not (Test-Path $apiExe)) {
    throw "API executable not found: $apiExe. Extract the complete IFCMMS ZIP before starting it."
}
if (-not (Test-Path $clientExe)) {
    throw "Windows client executable not found: $clientExe"
}

# Find the portable PostgreSQL command-line tools. The demo uses its own
# database cluster on port 5433 and never modifies the user's port-5432 cluster.
$pgCandidates = @(
    (Join-Path $env:USERPROFILE 'pgsql-portable-18.7\pgsql\bin'),
    (Join-Path $env:USERPROFILE 'Downloads\pgsql-portable-18.7\pgsql\bin')
)
$pgBin = $pgCandidates | Where-Object { Test-Path (Join-Path $_ 'pg_isready.exe') } | Select-Object -First 1
if (-not $pgBin) {
    throw 'PostgreSQL tools were not found. Expected pgsql-portable-18.7\pgsql\bin under the user profile or Downloads.'
}

$pgReady = Join-Path $pgBin 'pg_isready.exe'
$pgCtl = Join-Path $pgBin 'pg_ctl.exe'
$initdb = Join-Path $pgBin 'initdb.exe'
$psql = Join-Path $pgBin 'psql.exe'
$createdb = Join-Path $pgBin 'createdb.exe'
foreach ($toolPath in @($pgReady, $pgCtl, $initdb, $psql, $createdb, (Join-Path $pgBin 'postgres.exe'))) {
    if (-not (Test-Path $toolPath)) {
        throw "Required PostgreSQL tool is missing: $toolPath"
    }
}

# Refuse to overwrite an incomplete cluster. A completed cluster is persistent
# across demo launches, so demo records are retained until the user removes it.
if (-not (Test-Path (Join-Path $demoPgData 'PG_VERSION'))) {
    if (Test-Path $demoPgData) {
        $existingItems = @(Get-ChildItem -Force -Path $demoPgData -ErrorAction SilentlyContinue)
        if ($existingItems.Count -gt 0) {
            throw "An incomplete IFCMMS demo database folder exists at $demoPgData. Rename or remove that folder, then run this launcher again."
        }
    }
    else {
        New-Item -ItemType Directory -Force -Path $demoPgData | Out-Null
    }

    $passwordFile = Join-Path $localData 'postgres-init-password.tmp'
    [System.IO.File]::WriteAllText($passwordFile, $dbPassword + [Environment]::NewLine, [System.Text.Encoding]::ASCII)
    try {
        Write-Host 'Initializing the private IFCMMS demo database (first launch only)...'
        & $initdb -D $demoPgData -U $dbUser "--pwfile=$passwordFile" --auth-host=scram-sha-256 --auth-local=trust
        if ($LASTEXITCODE -ne 0) {
            throw 'PostgreSQL could not initialize the private IFCMMS demo database. Check that the PostgreSQL 18.7 tools match and that the local disk has free space.'
        }
    }
    finally {
        Remove-Item $passwordFile -Force -ErrorAction SilentlyContinue
    }
}

# Start only the private cluster owned by this demo. No CREATEDB grant is
# needed because initdb creates the local ifcmms role as the cluster superuser.
$postgresLog = Join-Path $logs 'postgres-demo.log'
& $pgCtl status -D $demoPgData 2>&1 | Out-Null
$pgStatus = $LASTEXITCODE
if ($pgStatus -ne 0) {
    Write-Host "Starting the private IFCMMS PostgreSQL server on 127.0.0.1:$dbPort..."
    & $pgCtl start -D $demoPgData -l $postgresLog -o "-h 127.0.0.1 -p $dbPort" -w -t 30
    if ($LASTEXITCODE -ne 0) {
        if (Test-Path $postgresLog) { Get-Content $postgresLog -Tail 30 }
        throw "Could not start the private IFCMMS PostgreSQL server on port $dbPort. Check the log: $postgresLog. Make sure port $dbPort is available."
    }
    Set-Content -Path $demoPgMarker -Value 'started-by-ifcmms-demo' -Encoding ASCII
}

$env:PGPASSWORD = $dbPassword
$ready = $false
for ($i = 0; $i -lt 30; $i++) {
    & $pgReady -h 127.0.0.1 -p $dbPort -q
    if ($LASTEXITCODE -eq 0) { $ready = $true; break }
    Start-Sleep -Seconds 1
}
if (-not $ready) {
    if (Test-Path $postgresLog) { Get-Content $postgresLog -Tail 30 }
    throw "The private IFCMMS PostgreSQL server did not become ready on port $dbPort. Check the log: $postgresLog"
}

$dbCheck = & $psql -w -h 127.0.0.1 -p $dbPort -U $dbUser -d postgres -tAc "SELECT 1 FROM pg_database WHERE datname = '$dbName';"
if ($LASTEXITCODE -ne 0) {
    throw 'Could not connect to the private IFCMMS demo PostgreSQL database. Check the PostgreSQL log and IFCMMS_DB_PASSWORD environment variable.'
}
if (($dbCheck | Out-String).Trim() -ne '1') {
    & $createdb -w -h 127.0.0.1 -p $dbPort -U $dbUser -O $dbUser $dbName
    if ($LASTEXITCODE -ne 0) {
        throw "Could not create the private demo database $dbName. Check the PostgreSQL log: $postgresLog"
    }
}

$existingApi = $false
try {
    Invoke-RestMethod -Uri "$apiUrl/health/live" -TimeoutSec 2 | Out-Null
    $existingApi = $true
}
catch { }
if ($existingApi) {
    throw "Port $apiPort is already serving an API. Stop the previous IFCMMS demo first with Stop-IFCMMS-Demo.cmd."
}

$randomBytes = New-Object byte[] 32
$rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
try { $rng.GetBytes($randomBytes) } finally { $rng.Dispose() }

$env:ASPNETCORE_ENVIRONMENT = 'Development'
$env:ASPNETCORE_URLS = $apiUrl
$env:ConnectionStrings__DefaultConnection = "Host=127.0.0.1;Port=$dbPort;Database=$dbName;Username=$dbUser;Password=$dbPassword"
$env:Authentication__DevelopmentSigningKey = [Convert]::ToBase64String($randomBytes)
$env:Authentication__DevelopmentIssuer = 'ifcmms-local-demo'
$env:Authentication__DevelopmentAudience = 'ifcmms-local-client'
$env:DevelopmentAuth__Username = 'demo-admin'
$env:DevelopmentAuth__Password = 'Demo-Only-2026!'
$env:DevelopmentAuth__UserId = '99999999-9999-4999-8999-999999999999'
$env:DevelopmentAuth__TenantId = '7d3e2d10-72e9-4ad3-9bc5-4f4d0b1a0001'
$env:Demo__EnableLocalLogin = 'true'
$env:Demo__SeedData = 'true'

$stdout = Join-Path $logs 'api-out.log'
$stderr = Join-Path $logs 'api-error.log'
$apiProcess = Start-Process -FilePath $apiExe -WorkingDirectory $root -PassThru -WindowStyle Hidden -RedirectStandardOutput $stdout -RedirectStandardError $stderr
Set-Content -Path $pidFile -Value $apiProcess.Id -Encoding ASCII

$apiHealthy = $false
for ($i = 0; $i -lt 90; $i++) {
    Start-Sleep -Seconds 1
    if ($apiProcess.HasExited) { break }
    try {
        $health = Invoke-RestMethod -Uri "$apiUrl/health/ready" -TimeoutSec 2
        if ($health.status -eq 'ready') { $apiHealthy = $true; break }
    }
    catch { }
}
if (-not $apiHealthy) {
    if (-not $apiProcess.HasExited) { Stop-Process -Id $apiProcess.Id -Force -ErrorAction SilentlyContinue }
    Remove-Item $pidFile -Force -ErrorAction SilentlyContinue
    Write-Host "API did not become ready. Error log: $stderr" -ForegroundColor Red
    if (Test-Path $stderr) { Get-Content $stderr -Tail 30 }
    if (Test-Path $stdout) { Get-Content $stdout -Tail 30 }
    throw 'Could not start the IFCMMS API service.'
}

Write-Host ''
Write-Host 'IFCMMS API is ready.' -ForegroundColor Green
Write-Host "API URL: $apiUrl"
Write-Host "Private demo database: 127.0.0.1:$dbPort/$dbName"
Write-Host 'Demo username: demo-admin'
Write-Host 'Demo password: Demo-Only-2026!'
Write-Host 'The demo uses a separate PostgreSQL cluster; your existing databases on port 5432 are not changed.'
Write-Host 'Local demo login is for this computer only. Do not expose it to a network.'
Write-Host ''

Start-Process -FilePath $clientExe -WorkingDirectory $root
Write-Host 'IFCMMS Windows client started. Use Stop-IFCMMS-Demo.cmd to stop the API and its private database server.'
