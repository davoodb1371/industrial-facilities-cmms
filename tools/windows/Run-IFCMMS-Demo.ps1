$ErrorActionPreference = 'Stop'

$root = $PSScriptRoot
$apiExe = Join-Path $root 'api\IndustrialFacilities.Api.exe'
$clientExe = Join-Path $root 'industrial_facilities_cmms.exe'
$port = 5080
$apiUrl = "http://127.0.0.1:$port"
$localData = Join-Path $env:LOCALAPPDATA 'IFCMMS'
$logs = Join-Path $localData 'logs'
$pidFile = Join-Path $localData 'api.pid'

New-Item -ItemType Directory -Force -Path $localData, $logs | Out-Null

if (-not (Test-Path $apiExe)) {
    throw ("فایل API پیدا نشد: " + $apiExe + [Environment]::NewLine + "بسته کامل IFCMMS را استخراج کن؛ نسخه قدیمی فقط فایل کلاینت داشت.")
}
if (-not (Test-Path $clientExe)) {
    throw ("فایل برنامه ویندوز پیدا نشد: " + $clientExe)
}

$pgCandidates = @(
    (Join-Path $env:USERPROFILE 'pgsql-portable-18.7\pgsql\bin'),
    (Join-Path $env:USERPROFILE 'Downloads\pgsql-portable-18.7\pgsql\bin')
)
$pgBin = $pgCandidates | Where-Object { Test-Path (Join-Path $_ 'pg_isready.exe') } | Select-Object -First 1
if (-not $pgBin) {
    throw 'ابزار PostgreSQL پیدا نشد. پوشه pgsql-portable-18.7\pgsql\bin باید در مسیر کاربر وجود داشته باشد.'
}

$pgReady = Join-Path $pgBin 'pg_isready.exe'
$pgCtl = Join-Path $pgBin 'pg_ctl.exe'
$pgDataCandidates = @(
    (Join-Path $env:USERPROFILE 'pgsql-portable-18.7\data'),
    (Join-Path $env:USERPROFILE 'Downloads\pgsql-portable-18.7\data')
)
$pgData = $pgDataCandidates | Where-Object { Test-Path (Join-Path $_ 'PG_VERSION') } | Select-Object -First 1

& $pgReady -h 127.0.0.1 -p 5432 -q
if ($LASTEXITCODE -ne 0) {
    if (-not $pgData -or -not (Test-Path $pgCtl)) {
        throw 'PostgreSQL اجرا نیست و مسیر داده برای راه‌اندازی خودکار پیدا نشد.'
    }

    $postgresLog = Join-Path $logs 'postgres.log'
    & $pgCtl start -D $pgData -l $postgresLog -o '-h 127.0.0.1 -p 5432'
    if ($LASTEXITCODE -ne 0) {
        throw ("راه‌اندازی PostgreSQL ناموفق بود. گزارش: " + $postgresLog)
    }

    $ready = $false
    for ($i = 0; $i -lt 30; $i++) {
        Start-Sleep -Seconds 1
        & $pgReady -h 127.0.0.1 -p 5432 -q
        if ($LASTEXITCODE -eq 0) { $ready = $true; break }
    }
    if (-not $ready) { throw 'PostgreSQL در زمان مقرر آماده نشد.' }
}

$dbPassword = if ($env:IFCMMS_DB_PASSWORD) { $env:IFCMMS_DB_PASSWORD } else { 'ifcmms_test_password' }
$env:PGPASSWORD = $dbPassword
$psql = Join-Path $pgBin 'psql.exe'
$createdb = Join-Path $pgBin 'createdb.exe'

$dbCheck = & $psql -h 127.0.0.1 -p 5432 -U ifcmms -d postgres -tAc "SELECT 1 FROM pg_database WHERE datname = 'ifcmms_dev';"
if ($LASTEXITCODE -ne 0) {
    throw 'اتصال به PostgreSQL با کاربر ifcmms ناموفق بود. متغیر IFCMMS_DB_PASSWORD را با رمز همین کاربر تنظیم کن.'
}
if (($dbCheck | Out-String).Trim() -ne '1') {
    & $createdb -h 127.0.0.1 -p 5432 -U ifcmms -O ifcmms ifcmms_dev
    if ($LASTEXITCODE -ne 0) {
        throw 'ساخت پایگاه داده ifcmms_dev ناموفق بود. کاربر ifcmms باید مجوز CREATEDB داشته باشد.'
    }
}

$existingApi = $false
try {
    Invoke-RestMethod -Uri "$apiUrl/health/live" -TimeoutSec 2 | Out-Null
    $existingApi = $true
}
catch { }
if ($existingApi) {
    throw ("پورت " + $port + " از قبل توسط یک API دیگر استفاده شده است. ابتدا Stop-IFCMMS-Demo.cmd را اجرا کن.")
}

$randomBytes = New-Object byte[] 32
$rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
try { $rng.GetBytes($randomBytes) } finally { $rng.Dispose() }

$env:ASPNETCORE_ENVIRONMENT = 'Development'
$env:ASPNETCORE_URLS = $apiUrl
$env:ConnectionStrings__DefaultConnection = "Host=127.0.0.1;Port=5432;Database=ifcmms_dev;Username=ifcmms;Password=$dbPassword"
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

$healthy = $false
for ($i = 0; $i -lt 90; $i++) {
    Start-Sleep -Seconds 1
    if ($apiProcess.HasExited) { break }
    try {
        $ready = Invoke-RestMethod -Uri "$apiUrl/health/ready" -TimeoutSec 2
        if ($ready.status -eq 'ready') { $healthy = $true; break }
    }
    catch { }
}
if (-not $healthy) {
    if (-not $apiProcess.HasExited) { Stop-Process -Id $apiProcess.Id -Force -ErrorAction SilentlyContinue }
    Remove-Item $pidFile -Force -ErrorAction SilentlyContinue
    Write-Host ("API آماده نشد. گزارش خطا: " + $stderr) -ForegroundColor Red
    if (Test-Path $stderr) { Get-Content $stderr -Tail 30 }
    if (Test-Path $stdout) { Get-Content $stdout -Tail 30 }
    throw 'راه‌اندازی سرویس CMMS ناموفق بود.'
}

Write-Host ''
Write-Host 'سرویس CMMS آماده است.' -ForegroundColor Green
Write-Host "API: $apiUrl"
Write-Host 'نام کاربری دمو: demo-admin'
Write-Host 'رمز عبور دمو: Demo-Only-2026!'
Write-Host 'این ورود فقط روی همین رایانه و برای محیط نمونه است؛ برای تولید استفاده نشود.'
Write-Host ''

Start-Process -FilePath $clientExe -WorkingDirectory $root
Write-Host 'برنامه ویندوز باز شد. برای بستن سرویس، Stop-IFCMMS-Demo.cmd را اجرا کن.'
