$ErrorActionPreference = 'Stop'

$psql = $env:FIELDOPS_PSQL_PATH
if ([string]::IsNullOrWhiteSpace($psql)) {
    $psql = 'C:\Program Files\PostgreSQL\19\bin\psql.exe'
}
if (-not (Test-Path $psql)) {
    throw "psql was not found at '$psql'. Set FIELDOPS_PSQL_PATH to your psql.exe path."
}

$passFile = Join-Path $PSScriptRoot '.pgpass.local'
if (Test-Path $passFile) {
    $env:PGPASSFILE = $passFile
} else {
    $securePassword = Read-Host 'PostgreSQL admin password for local setup' -AsSecureString
    $passwordPointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($securePassword)
    try {
        $env:PGPASSWORD = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($passwordPointer)
    } finally {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($passwordPointer)
    }
}

function Invoke-Postgres([string]$sql) {
    $result = & $psql -h 127.0.0.1 -p 5432 -U postgres -d postgres -w -v ON_ERROR_STOP=1 -tAc $sql 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "PostgreSQL setup command failed: $result"
    }
    return (($result | Out-String).Trim())
}

function New-RandomHex([int]$byteCount) {
    $bytes = New-Object byte[] $byteCount
    $generator = [Security.Cryptography.RandomNumberGenerator]::Create()
    try {
        $generator.GetBytes($bytes)
    } finally {
        $generator.Dispose()
    }
    return [BitConverter]::ToString($bytes).Replace('-', '').ToLowerInvariant()
}

try {
    $appPassword = New-RandomHex 32

    $roleExists = Invoke-Postgres "SELECT 1 FROM pg_roles WHERE rolname = 'fieldops_app'"
    if ($roleExists -eq '1') {
        Invoke-Postgres "ALTER ROLE fieldops_app WITH LOGIN PASSWORD '$appPassword'" | Out-Null
    } else {
        Invoke-Postgres "CREATE ROLE fieldops_app LOGIN PASSWORD '$appPassword'" | Out-Null
    }

    $databaseExists = Invoke-Postgres "SELECT 1 FROM pg_database WHERE datname = 'fieldops'"
    if ($databaseExists -eq '1') {
        Invoke-Postgres 'ALTER DATABASE fieldops OWNER TO fieldops_app' | Out-Null
    } else {
        Invoke-Postgres 'CREATE DATABASE fieldops OWNER fieldops_app' | Out-Null
    }

	$usernameA = 'fieldtech-a'
	$usernameB = 'fieldtech-b'
	$passwordA = New-RandomHex 32
	$passwordB = New-RandomHex 32

	$databaseURL = "postgres://fieldops_app:$appPassword@127.0.0.1:5432/fieldops?sslmode=disable"
	$envContents = @"
FIELDOPS_DATABASE_URL=$databaseURL
FIELDOPS_ADDR=127.0.0.1:8080
FIELDOPS_USER_A=$usernameA
FIELDOPS_PASSWORD_A=$passwordA
FIELDOPS_USER_B=$usernameB
FIELDOPS_PASSWORD_B=$passwordB
FIELDOPS_UPLOAD_DIR=data/uploads
"@
	$envPath = Join-Path $PSScriptRoot '.env.local'
	[IO.File]::WriteAllText($envPath, $envContents, [Text.UTF8Encoding]::new($false))

	Write-Host 'Created the local fieldops database and fieldops_app role.'
	Write-Host 'Generated two local login credentials and wrote backend/.env.local.'
	Write-Host 'The API applies migrations, seeds demo data, and hashes credentials on startup.'
	Write-Host 'Keep .env.local and backend/data/uploads private; this local setup is not production-ready.'
} finally {
    Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
    Remove-Item Env:PGPASSFILE -ErrorAction SilentlyContinue
    if (Test-Path $passFile) {
        Remove-Item $passFile -Force
    }
}
