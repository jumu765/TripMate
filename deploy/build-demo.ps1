# Builds the TripMate client-preview web app (demo data only) into build\web_demo.
# Uses deploy\demo.env, never the real .env. Does not touch the Android build.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root
$env:Path = "C:\src\flutter\bin;$env:Path"
flutter build web --release --dart-define-from-file=deploy/demo.env --output build/web_demo
if ($LASTEXITCODE -ne 0) { throw "Web build failed" }
if (-not (Test-Path "$root\build\web_demo\index.html")) { throw "Build output missing" }
Write-Host "Built: $root\build\web_demo"
