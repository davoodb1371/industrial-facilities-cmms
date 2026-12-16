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
$demoSigningKeyPath = Join-Path $localData 'demo-signing-key.bin'
$demoUsername = 'demo-admin'
$demoPassword = 'Demo-Only-2026!'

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

# Preserve incomplete or legacy demo clusters, but never silently delete them.
$postgresLog = Join-Path $logs 'postgres-demo.log'
$launcherLog = Join-Path $logs 'launcher-startup.log'
$env:PGPASSWORD = $dbPassword

function Write-LauncherStatus {
    param([string]$Message)
    $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $line = "$timestamp $Message"
    Write-Host $Message
    Add-Content -LiteralPath $launcherLog -Value $line -Encoding ASCII
}

Add-Content -LiteralPath $launcherLog -Value ("`r`n--- IFCMMS startup " + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + " ---") -Encoding ASCII

function Initialize-PrivateDemoCluster {
    if (Test-Path $demoPgData) {
        $items = @(Get-ChildItem -Force -Path $demoPgData -ErrorAction SilentlyContinue)
        if ($items.Count -gt 0) {
            throw "Refusing to initialize over a non-empty PostgreSQL folder: $demoPgData"
        }
    }
    else {
        New-Item -ItemType Directory -Force -Path $demoPgData | Out-Null
    }

    $passwordFile = Join-Path $localData 'postgres-init-password.tmp'
    [System.IO.File]::WriteAllText($passwordFile, $dbPassword + [Environment]::NewLine, [System.Text.Encoding]::ASCII)
    try {
        Write-LauncherStatus 'Initializing the private IFCMMS demo database with UTF-8 encoding...'
        $initOutput = & $initdb -D $demoPgData -U $dbUser "--pwfile=$passwordFile" --auth-host=scram-sha-256 --auth-local=trust --locale=C --encoding=UTF8 2>&1
        $initExitCode = $LASTEXITCODE
        $initOutput | ForEach-Object { Write-Host $_ }
        if ($initExitCode -ne 0) {
            throw 'PostgreSQL could not initialize the private UTF-8 demo database. Check that the PostgreSQL 18.7 tools match and that the local disk has free space.'
        }
    }
    finally {
        Remove-Item $passwordFile -Force -ErrorAction SilentlyContinue
    }
}

function Start-PrivateDemoCluster {
    Write-LauncherStatus "Step 1/5: Checking the private PostgreSQL server on 127.0.0.1:$dbPort..."
    & $pgReady -h 127.0.0.1 -p $dbPort -q
    $portAlreadyReady = ($LASTEXITCODE -eq 0)

    if ($portAlreadyReady) {
        Write-LauncherStatus "PostgreSQL is already accepting connections on port $dbPort; checking the demo database."
    }
    else {
        & $pgCtl status -D $demoPgData 2>&1 | Out-Null
        $clusterIsRunning = ($LASTEXITCODE -eq 0)
        if (-not $clusterIsRunning) {
            Write-LauncherStatus "Starting private PostgreSQL with a 45-second hard timeout. Detailed log: $postgresLog"
            $pgCtlStdout = Join-Path $logs 'pg-ctl-start-out.log'
            $pgCtlStderr = Join-Path $logs 'pg-ctl-start-error.log'
            Remove-Item $pgCtlStdout, $pgCtlStderr -Force -ErrorAction SilentlyContinue

            # Run pg_ctl as a separate process. A direct native PowerShell call can
            # block indefinitely even when pg_ctl has its own -t timeout; bounding
            # the parent process prevents the launcher from hanging forever.
            $pgCtlArguments = 'start -D "' + $demoPgData + '" -l "' + $postgresLog + '" -o "-h 127.0.0.1 -p ' + $dbPort + '" -w -t 30'
            $pgCtlProcess = Start-Process -FilePath $pgCtl -ArgumentList $pgCtlArguments -PassThru -WindowStyle Hidden -RedirectStandardOutput $pgCtlStdout -RedirectStandardError $pgCtlStderr

            $pgCtlFinished = $false
            for ($waitSecond = 1; $waitSecond -le 45; $waitSecond++) {
                if ($pgCtlProcess.WaitForExit(1000)) {
                    $pgCtlFinished = $true
                    break
                }
                if (($waitSecond % 5) -eq 0) {
                    Write-LauncherStatus "PostgreSQL start command is still running ($waitSecond/45 seconds)..."
                    if (Test-Path $postgresLog) { Get-Content $postgresLog -Tail 4 }
                }
            }

            if (-not $pgCtlFinished) {
                Write-LauncherStatus "WARNING: pg_ctl exceeded 45 seconds. Stopping the waiting pg_ctl process and checking whether PostgreSQL actually started."
                Stop-Process -Id $pgCtlProcess.Id -Force -ErrorAction SilentlyContinue
                $pgCtlProcess.Refresh()
            }

            if (Test-Path $pgCtlStdout) {
                Get-Content $pgCtlStdout -Tail 20 | ForEach-Object { Write-Host $_; Add-Content -LiteralPath $launcherLog -Value ([string]$_) -Encoding ASCII }
            }
            if (Test-Path $pgCtlStderr) {
                Get-Content $pgCtlStderr -Tail 20 | ForEach-Object { Write-Host $_; Add-Content -LiteralPath $launcherLog -Value ([string]$_) -Encoding ASCII }
            }

            $startReady = $false
            for ($readySecond = 0; $readySecond -lt 15; $readySecond++) {
                & $pgReady -h 127.0.0.1 -p $dbPort -q
                if ($LASTEXITCODE -eq 0) { $startReady = $true; break }
                Start-Sleep -Seconds 1
            }
            if (-not $startReady) {
                Write-LauncherStatus "ERROR: PostgreSQL did not become ready after the bounded startup attempt. Last server log lines follow."
                if (Test-Path $postgresLog) { Get-Content $postgresLog -Tail 50 }
                throw "Could not start private PostgreSQL on port $dbPort. Startup details: $launcherLog, $pgCtlStdout, $pgCtlStderr and $postgresLog"
            }

            if ($pgCtlFinished -and $pgCtlProcess.ExitCode -ne 0) {
                Write-LauncherStatus "WARNING: pg_ctl returned exit code $($pgCtlProcess.ExitCode), but PostgreSQL is accepting connections. Continuing to verify the database."
            }
            Set-Content -Path $demoPgMarker -Value 'started-by-ifcmms-demo' -Encoding ASCII
        }
        else {
            Write-LauncherStatus "PostgreSQL cluster process exists; waiting for port $dbPort to accept connections."
        }
    }

    $isReady = $false
    for ($attempt = 0; $attempt -lt 30; $attempt++) {
        & $pgReady -h 127.0.0.1 -p $dbPort -q
        if ($LASTEXITCODE -eq 0) { $isReady = $true; break }
        if (($attempt % 5) -eq 0) {
            Write-LauncherStatus "Waiting for PostgreSQL readiness ($attempt/30 seconds)..."
        }
        Start-Sleep -Seconds 1
    }
    if (-not $isReady) {
        Write-LauncherStatus "ERROR: PostgreSQL is not ready on port $dbPort."
        if (Test-Path $postgresLog) { Get-Content $postgresLog -Tail 30 }
        throw "The private IFCMMS PostgreSQL server did not become ready. Startup details: $launcherLog and $postgresLog"
    }

    Write-LauncherStatus "Step 2/5: PostgreSQL is ready. Verifying UTF-8 encoding and credentials..."
    $encoding = & $psql -w -h 127.0.0.1 -p $dbPort -U $dbUser -d postgres -tAc "SHOW server_encoding;"
    $encodingExitCode = $LASTEXITCODE
    if ($encodingExitCode -ne 0) {
        throw "Could not inspect PostgreSQL encoding or authenticate as $dbUser. Check $launcherLog and $postgresLog."
    }
    Write-LauncherStatus "PostgreSQL connection verified. Server encoding: $(($encoding | Out-String).Trim())"
    return ($encoding | Out-String).Trim()
}

if (-not (Test-Path (Join-Path $demoPgData 'PG_VERSION'))) {
    if (Test-Path $demoPgData) {
        $incompleteItems = @(Get-ChildItem -Force -Path $demoPgData -ErrorAction SilentlyContinue)
        if ($incompleteItems.Count -gt 0) {
            $incompleteBackup = Join-Path $localData ("postgres-data-incomplete-" + (Get-Date -Format 'yyyyMMdd-HHmmss'))
            Move-Item -LiteralPath $demoPgData -Destination $incompleteBackup
            Write-Host "Preserved incomplete previous demo data at: $incompleteBackup" -ForegroundColor Yellow
        }
    }
    Initialize-PrivateDemoCluster
}

# Existing demo clusters are checked on startup. A legacy WIN1252 cluster is
# stopped and moved aside intact; a fresh UTF-8 cluster is then initialized.
$serverEncoding = Start-PrivateDemoCluster
if ($serverEncoding -ne 'UTF8') {
    Write-LauncherStatus "The previous demo database uses $serverEncoding. Preserving it and creating a UTF-8 database for Persian text..."
    & $pgCtl stop -D $demoPgData -m fast -w -t 30 | Out-Null
    if ($LASTEXITCODE -ne 0) {
        throw "Could not stop the old demo database before replacing its encoding. Check: $postgresLog"
    }

    $legacyBackup = Join-Path $localData ("postgres-data-legacy-" + $serverEncoding + "-" + (Get-Date -Format 'yyyyMMdd-HHmmss'))
    Move-Item -LiteralPath $demoPgData -Destination $legacyBackup
    Remove-Item $demoPgMarker -Force -ErrorAction SilentlyContinue
    Write-Host "Previous demo database preserved at: $legacyBackup" -ForegroundColor Yellow

    Initialize-PrivateDemoCluster
    $serverEncoding = Start-PrivateDemoCluster
}
if ($serverEncoding -ne 'UTF8') {
    throw "The private demo PostgreSQL cluster must use UTF8, but it reports $serverEncoding."
}

Write-LauncherStatus "Step 3/5: Checking demo database '$dbName'..."
$dbCheck = & $psql -w -h 127.0.0.1 -p $dbPort -U $dbUser -d postgres -tAc "SELECT 1 FROM pg_database WHERE datname = '$dbName';"
if ($LASTEXITCODE -ne 0) {
    throw 'Could not connect to the private IFCMMS demo PostgreSQL database. Check the PostgreSQL log and IFCMMS_DB_PASSWORD environment variable.'
}
if (($dbCheck | Out-String).Trim() -ne '1') {
    Write-LauncherStatus "Creating demo database '$dbName'..."
    & $createdb -w -h 127.0.0.1 -p $dbPort -U $dbUser -O $dbUser $dbName
    if ($LASTEXITCODE -ne 0) {
        throw "Could not create the private demo database $dbName. Check the PostgreSQL log: $postgresLog"
    }
}

$dbEncoding = & $psql -w -h 127.0.0.1 -p $dbPort -U $dbUser -d $dbName -tAc "SHOW server_encoding;"
if ($LASTEXITCODE -ne 0 -or ($dbEncoding | Out-String).Trim() -ne 'UTF8') {
    throw "The $dbName database is not using UTF8. The demo API cannot safely store Persian text."
}


Write-LauncherStatus 'Step 4/5: Checking and starting the IFCMMS API service...'
$existingApi = $false
try {
    Invoke-RestMethod -Uri "$apiUrl/health/live" -TimeoutSec 2 | Out-Null
    $existingApi = $true
}
catch { }
if ($existingApi) {
    throw "Port $apiPort is already serving an API. Stop the previous IFCMMS demo first with Stop-IFCMMS-Demo.cmd."
}

# Keep the signing key stable across API restarts. The client stores its JWT
# in Windows secure storage; rotating this key at every launch invalidates the
# saved token and causes a 401 on the next protected API request.
$signingKeyBytes = $null
if (Test-Path $demoSigningKeyPath) {
    try { $signingKeyBytes = [System.IO.File]::ReadAllBytes($demoSigningKeyPath) }
    catch { $signingKeyBytes = $null }
}
if ($null -eq $signingKeyBytes -or $signingKeyBytes.Length -ne 32) {
    if (Test-Path $demoSigningKeyPath) {
        $invalidKeyBackup = Join-Path $localData ("demo-signing-key-invalid-" + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.bin')
        Move-Item -LiteralPath $demoSigningKeyPath -Destination $invalidKeyBackup -Force
        Write-LauncherStatus "The previous local signing key was invalid and has been preserved at $invalidKeyBackup. Existing demo sessions will need one fresh login."
    }
    $signingKeyBytes = New-Object byte[] 32
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    try { $rng.GetBytes($signingKeyBytes) } finally { $rng.Dispose() }
    [System.IO.File]::WriteAllBytes($demoSigningKeyPath, $signingKeyBytes)
    Write-LauncherStatus 'Created a protected per-user signing key for the local demo. It will remain stable between launches.'
}

$env:ASPNETCORE_ENVIRONMENT = 'Development'
$env:ASPNETCORE_URLS = $apiUrl
$env:ConnectionStrings__DefaultConnection = "Host=127.0.0.1;Port=$dbPort;Database=$dbName;Username=$dbUser;Password=$dbPassword"
$env:Authentication__DevelopmentSigningKey = [Convert]::ToBase64String($signingKeyBytes)
$env:Authentication__DevelopmentIssuer = 'ifcmms-local-demo'
$env:Authentication__DevelopmentAudience = 'ifcmms-local-client'
$env:DevelopmentAuth__Username = $demoUsername
$env:DevelopmentAuth__Password = $demoPassword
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
    if (($i % 10) -eq 0) { Write-LauncherStatus "Waiting for API readiness ($i/90 seconds)..." }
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

# A successful database health check does not prove that a saved desktop
# session can authenticate. Verify the local login endpoint and one protected
# maintenance endpoint before starting the Flutter client.
try {
    $loginBody = @{ username = $demoUsername; password = $demoPassword } | ConvertTo-Json -Compress
    $loginResult = Invoke-RestMethod -Method Post -Uri "$apiUrl/api/v1/dev-auth/login" -ContentType 'application/json' -Body $loginBody -TimeoutSec 10
    if ([string]::IsNullOrWhiteSpace([string]$loginResult.accessToken)) {
        throw 'The demo login endpoint returned no access token.'
    }
    $authHeaders = @{ Authorization = "Bearer $($loginResult.accessToken)" }
    $null = Invoke-RestMethod -Method Get -Uri "$apiUrl/api/v1/preventive-maintenance/plans" -Headers $authHeaders -TimeoutSec 10
    Write-LauncherStatus 'Local demo login and protected API access were verified successfully.'
}
catch {
    $authError = $_.Exception.Message
    Write-LauncherStatus "ERROR: API health is ready, but the local demo authentication check failed: $authError"
    if (Test-Path $stderr) { Get-Content $stderr -Tail 30 }
    if (Test-Path $stdout) { Get-Content $stdout -Tail 30 }
    throw "The API started but authentication failed before the client opened. Check the API logs in $logs. Last error: $authError"
}

Write-Host ''
Write-LauncherStatus 'IFCMMS API is ready.'
Write-Host "API URL: $apiUrl"
Write-Host "Private demo database: 127.0.0.1:$dbPort/$dbName"
Write-Host "Demo username: $demoUsername"
Write-Host "Demo password: $demoPassword"
Write-Host 'The demo uses a separate PostgreSQL cluster; your existing databases on port 5432 are not changed.'
Write-Host 'Local demo login is for this computer only. Do not expose it to a network.'
Write-Host ''

# Flutter Windows executables link against the MSVC runtime. The package now
# carries these redistributable DLLs beside the executable so a clean Windows
# installation can start the client without a separate VC++ installation.
$requiredRuntimeFiles = @('msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll')
foreach ($runtimeFile in $requiredRuntimeFiles) {
    if (-not (Test-Path (Join-Path $root $runtimeFile))) {
        throw "The Windows package is incomplete: required runtime file is missing: $runtimeFile"
    }
}

$clientStdout = Join-Path $logs 'client-out.log'
$clientStderr = Join-Path $logs 'client-error.log'
$clientPidFile = Join-Path $localData 'client.pid'
Remove-Item $clientStdout, $clientStderr -Force -ErrorAction SilentlyContinue

try {
    Write-LauncherStatus 'Step 5/5: Starting the IFCMMS Windows client...'
    $clientProcess = Start-Process -FilePath $clientExe -WorkingDirectory $root -PassThru -WindowStyle Normal -RedirectStandardOutput $clientStdout -RedirectStandardError $clientStderr
    Set-Content -Path $clientPidFile -Value $clientProcess.Id -Encoding ASCII

    # Detect immediate loader or startup failures instead of reporting a false success.
    Start-Sleep -Seconds 4
    $clientProcess.Refresh()
    if ($clientProcess.HasExited) {
        $exitCode = $clientProcess.ExitCode
        if (Test-Path $clientStderr) { Get-Content $clientStderr -Tail 30 }
        if (Test-Path $clientStdout) { Get-Content $clientStdout -Tail 30 }
        Remove-Item $clientPidFile -Force -ErrorAction SilentlyContinue
        throw "The IFCMMS Windows client exited during startup (exit code $exitCode). Client logs: $clientStdout and $clientStderr"
    }

    Write-Host ''
    Write-LauncherStatus 'IFCMMS Windows client started successfully.'
    Write-Host "Client process ID: $($clientProcess.Id)"
    Write-Host "Client logs: $clientStdout"
    Write-Host 'Use Stop-IFCMMS-Demo.cmd to stop the client, API and private database server.'
}
catch {
    Write-Host "Could not start the IFCMMS Windows client: $($_.Exception.Message)" -ForegroundColor Red
    if (Test-Path $clientStderr) { Get-Content $clientStderr -Tail 30 }
    throw
}
