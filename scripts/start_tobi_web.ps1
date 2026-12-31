# Launches Tobi Backend (with auto-reload), Web App Server, Admin Dashboard, and Auto-Sync Watcher
param(
    [int]$WebPort = 5319,
    [int]$ApiPort = 8000,
    [switch]$OpenBrowser = $true
)

$root = Split-Path -Parent $PSScriptRoot
$backendDir = Join-Path $root "local_backend"
$webDir = Join-Path $root "build\web"
$watchScript = Join-Path $PSScriptRoot "watch_web.ps1"

Write-Host "=====================================================" -ForegroundColor Cyan
Write-Host "   Tobi AI • Web App + Admin Console + Auto-Sync     " -ForegroundColor Cyan
Write-Host "=====================================================" -ForegroundColor Cyan

# Start FastAPI backend with --reload so Python / Admin UI edits update instantaneously
Start-Process powershell -ArgumentList @(
    "-NoExit",
    "-Command",
    "`$env:CORS_ALLOW_ORIGINS='http://localhost:$WebPort,http://127.0.0.1:$WebPort'; Set-Location '$backendDir'; python -m uvicorn app.main:app --host 127.0.0.1 --port $ApiPort --reload"
) -WindowStyle Minimized

# Start static HTTP server for Flutter Web build
Start-Process powershell -ArgumentList @(
    "-NoExit",
    "-Command",
    "python -m http.server $WebPort --bind 127.0.0.1 --directory '$webDir'"
) -WindowStyle Minimized

# Start auto-rebuild watcher so saving any Dart/UI change auto-updates the browser
Start-Process powershell -ArgumentList @(
    "-NoExit",
    "-ExecutionPolicy", "Bypass",
    "-File", "'$watchScript'"
) -WindowStyle Minimized

Start-Sleep -Seconds 2
Write-Host ""
Write-Host "  Tobi Web App   : http://127.0.0.1:$WebPort" -ForegroundColor Green
Write-Host "  Admin Console  : http://127.0.0.1:$ApiPort/admin" -ForegroundColor Yellow
Write-Host "  API Health     : http://127.0.0.1:$ApiPort/health" -ForegroundColor Cyan
Write-Host ""
Write-Host "To view your local Admin Access Key, run:" -ForegroundColor White
Write-Host "  cd local_backend; python -m app.admin_key" -ForegroundColor Gray
Write-Host ""

if ($OpenBrowser) {
    Start-Process "http://127.0.0.1:$WebPort"
    Start-Process "http://127.0.0.1:$ApiPort/admin"
}
