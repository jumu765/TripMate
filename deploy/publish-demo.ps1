# Publishes the TripMate CLIENT DEMO to https://tripmate-demo.pages.dev
# Uploads ONLY build\web_demo (demo-mode web build, no secrets, no source code).
# Usage (from the project folder):
#   powershell -ExecutionPolicy Bypass -File deploy\publish-demo.ps1          # rebuild + publish
#   powershell -ExecutionPolicy Bypass -File deploy\publish-demo.ps1 -NoBuild # publish existing build
param([switch]$NoBuild)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $NoBuild) { & "$PSScriptRoot\build-demo.ps1" }
$out = Join-Path $root 'build\web_demo'
if (-not (Test-Path "$out\index.html")) { throw "No demo build found. Run without -NoBuild." }
Copy-Item "$PSScriptRoot\pages_headers" "$out\_headers" -Force
Set-Content -Path "$out\robots.txt" -Value "User-agent: *`nDisallow: /" -Encoding ascii
$env:WRANGLER_HIDE_BANNER = 'true'
Push-Location $PSScriptRoot   # keep Wrangler from auto-configuring the project root
try {
  npx --yes wrangler@3 pages deploy ..\build\web_demo --project-name tripmate-demo --branch main --commit-dirty=true
  if ($LASTEXITCODE -ne 0) { throw "Publish failed" }
} finally { Pop-Location }
Write-Host "Live: https://tripmate-demo.pages.dev"
