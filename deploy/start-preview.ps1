# Starts the local demo server (127.0.0.1:8080) and a temporary Cloudflare
# quick tunnel, then prints the public https://....trycloudflare.com link.
# Stop both with deploy\stop-preview.ps1.
param([int]$Port = 8080)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$logs = Join-Path $PSScriptRoot 'logs'
$pidFile = Join-Path $PSScriptRoot '.preview-pids'
$cloudflared = 'C:\Program Files (x86)\cloudflared\cloudflared.exe'

if (Test-Path $pidFile) { throw "Preview already running. Run deploy\stop-preview.ps1 first." }
if (-not (Test-Path "$root\build\web_demo\index.html")) { throw "No build. Run deploy\build-demo.ps1 first." }
New-Item -ItemType Directory -Force $logs | Out-Null
$tunnelLog = Join-Path $logs 'tunnel.log'
if (Test-Path $tunnelLog) { Remove-Item $tunnelLog }

$server = Start-Process python -ArgumentList '-I', '-u', "`"$PSScriptRoot\serve_web.py`"", $Port `
  -WindowStyle Hidden -PassThru -RedirectStandardOutput "$logs\server.log" -RedirectStandardError "$logs\server-err.log"
Start-Sleep -Seconds 2
try { Invoke-WebRequest "http://127.0.0.1:$Port/" -UseBasicParsing -TimeoutSec 10 | Out-Null }
catch { Stop-Process -Id $server.Id -ErrorAction SilentlyContinue; throw "Local server did not start (port $Port busy?). See deploy\logs\server-err.log" }

# Cloudflare's free quick-tunnel service sometimes refuses a request
# ("failed to parse quick Tunnel ID"); retry a few times.
$url = $null
for ($attempt = 1; $attempt -le 4 -and -not $url; $attempt++) {
  if (Test-Path $tunnelLog) { Remove-Item $tunnelLog }
  $tunnel = Start-Process $cloudflared -ArgumentList 'tunnel', '--no-autoupdate', '--url', "http://127.0.0.1:$Port" `
    -WindowStyle Hidden -PassThru -RedirectStandardOutput "$logs\tunnel-out.log" -RedirectStandardError $tunnelLog
  "$($server.Id) $($tunnel.Id)" | Set-Content -Encoding ascii $pidFile
  for ($i = 0; $i -lt 60 -and -not $url -and -not $tunnel.HasExited; $i++) {
    Start-Sleep -Seconds 1
    if (Test-Path $tunnelLog) {
      $m = Select-String -Path $tunnelLog -Pattern 'https://[a-z0-9-]+\.trycloudflare\.com' | Select-Object -First 1
      if ($m) { $url = $m.Matches[0].Value }
    }
  }
  if (-not $url) { Write-Host "Tunnel attempt $attempt failed, retrying..."; Start-Sleep -Seconds (10 * $attempt) }
}
Write-Host "Local preview : http://127.0.0.1:$Port/"
if ($url) {
  Write-Host "Public link   : $url"
  Write-Host "(A new link can take about a minute to start working.)"
} else {
  Write-Host "Tunnel URL not found yet. Check deploy\logs\tunnel.log"
}
