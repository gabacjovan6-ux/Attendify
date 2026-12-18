# Creates a disposable loopback-only database. Never targets a Supabase project.
param([switch]$WithClient)
$ErrorActionPreference = 'Stop'
$bin = Join-Path $env:USERPROFILE 'develop\attendify-pg\pgsql\bin'
$root = Join-Path $env:TEMP ('attendify-pg-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root | Out-Null
$env:PGPORT = [string](Get-Random -Minimum 49160 -Maximum 59999)
$env:PGHOST = '127.0.0.1'
$env:PGUSER = 'postgres'
$env:PGDATABASE = 'postgres'
$env:PGPASSWORD = [guid]::NewGuid().ToString('N') + [guid]::NewGuid().ToString('N')
$passfile = Join-Path $root 'initial.txt'
Set-Content -LiteralPath $passfile -Value $env:PGPASSWORD -Encoding Ascii
$data = Join-Path $root 'data'
try {
  & "$bin\initdb.exe" -D $data -U postgres --auth=scram-sha-256 --pwfile=$passfile --locale=C --encoding=UTF8 --no-sync | Out-Null
  if ($LASTEXITCODE) {throw 'initdb failed'}
  Remove-Item -LiteralPath $passfile
  & "$bin\pg_ctl.exe" -D $data -l "$root\server.log" -o "-p $env:PGPORT -h 127.0.0.1" -w start
  if ($LASTEXITCODE) {Get-Content "$root\server.log"; throw 'Database startup failed'}
  try {
    $scripts = @("$PSScriptRoot\..\supabase\tests\fixture.sql")
    $scripts += @(Get-ChildItem -LiteralPath "$PSScriptRoot\..\supabase\migrations" -Filter '*.sql' | Sort-Object Name | Select-Object -ExpandProperty FullName)
    $scripts += "$PSScriptRoot\..\supabase\tests\acceptance.sql"
    foreach ($script in $scripts) {
      & "$bin\psql.exe" -X -q -v ON_ERROR_STOP=1 -f $script
      if ($LASTEXITCODE) {throw "Failed script $script"}
    }
    Write-Output 'PostgreSQL acceptance checks passed'
    if ($WithClient) {
      . "$PSScriptRoot\env.ps1"
      $env:ATTENDIFY_FIXTURE_PSQL = Join-Path $bin 'psql.exe'
      $env:PGCLIENTENCODING = 'UTF8'
      Push-Location "$PSScriptRoot\..\app"
      try {
        & flutter test --no-pub -r expanded tool/db_roundtrip_test.dart
        if ($LASTEXITCODE) { throw 'Client round-trip check failed' }
      } finally {
        Pop-Location
        Remove-Item Env:ATTENDIFY_FIXTURE_PSQL -ErrorAction SilentlyContinue
      }
    }
  } finally { & "$bin\pg_ctl.exe" -D $data -m fast -w stop }
} finally {
  Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
  if (Test-Path -LiteralPath $passfile) {Remove-Item -LiteralPath $passfile}
  $resolved=(Resolve-Path -LiteralPath $root).Path
  if ((Split-Path -Parent $resolved) -eq (Resolve-Path -LiteralPath $env:TEMP).Path -and (Split-Path -Leaf $resolved) -match '^attendify-pg-[a-f0-9]{32}$' -and !(Test-Path -LiteralPath "$data\postmaster.pid")) {
    Remove-Item -LiteralPath $resolved -Force -Recurse
  }
}
