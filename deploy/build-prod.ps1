# Builds the TripMate PRODUCTION web app into build\web_prod.
# Uses the project .env (hosted Supabase URL + publishable key only; both are
# public by design and protected by Row Level Security). Never put secret or
# service-role keys in .env: the app refuses to start with one.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root
$env:Path = "C:\src\flutter\bin;$env:Path"
if (-not (Select-String -Path "$root\.env" -Pattern '^SUPABASE_URL=https://' -Quiet)) {
  throw ".env must point at the hosted Supabase project (https://...)"
}
flutter build web --release --dart-define-from-file=.env --output build/web_prod
if ($LASTEXITCODE -ne 0) { throw "Web build failed" }
if (-not (Test-Path "$root\build\web_prod\main.dart.js")) { throw "Build output missing" }
Write-Host "Built: $root\build\web_prod"
