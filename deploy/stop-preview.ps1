# Stops the server and tunnel started by deploy\start-preview.ps1.
$pidFile = Join-Path $PSScriptRoot '.preview-pids'
if (-not (Test-Path $pidFile)) { Write-Host "No preview recorded as running."; return }
foreach ($id in (Get-Content $pidFile) -split '\s+') {
  if ($id) { try { Stop-Process -Id ([int]$id) -Force -ErrorAction Stop; Write-Host "Stopped $id" } catch { Write-Host "Process $id already gone" } }
}
Remove-Item $pidFile
Write-Host "Preview stopped. The public link no longer works."
