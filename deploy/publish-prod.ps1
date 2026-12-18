# Publishes the TripMate PRODUCTION web app to https://tripmate-8hr.pages.dev
# (Cloudflare Pages project "tripmate", free plan, HTTPS by Cloudflare).
# Uploads ONLY build\web_prod. The demo site (tripmate-demo) is separate.
# Usage (from the project folder):
#   powershell -ExecutionPolicy Bypass -File deploy\publish-prod.ps1          # rebuild + publish
#   powershell -ExecutionPolicy Bypass -File deploy\publish-prod.ps1 -NoBuild # publish existing build
param([switch]$NoBuild)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $NoBuild) { & "$PSScriptRoot\build-prod.ps1" }
$out = Join-Path $root 'build\web_prod'
if (-not (Test-Path "$out\main.dart.js")) { throw "No production build found. Run without -NoBuild." }
Copy-Item "$PSScriptRoot\prod_headers" "$out\_headers" -Force
Copy-Item "$PSScriptRoot\prod_redirects" "$out\_redirects" -Force
$env:WRANGLER_HIDE_BANNER = 'true'
Push-Location $PSScriptRoot
try {
  npx --yes wrangler@3 pages deploy ..\build\web_prod --project-name tripmate --branch main --commit-dirty=true
  if ($LASTEXITCODE -ne 0) { throw "Publish failed" }
} finally { Pop-Location }
Write-Host "Live: https://tripmate-8hr.pages.dev"
