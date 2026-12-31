# Watches Flutter source files and automatically rebuilds build/web
# so any open browser tab on http://127.0.0.1:5319 auto-reloads with your edits.
$ErrorActionPreference = "Continue"
$root = Split-Path -Parent $PSScriptRoot
$flutter = "C:\src\flutter\bin\flutter.bat"
$stampFile = Join-Path $root "build\web\__tobi_build_version.json"

function Write-BuildStamp {
    $ver = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds().ToString()
    $json = "{`"version`": `"$ver`", `"updated_at`": `"$((Get-Date).ToUniversalTime().ToString('o'))`"}"
    New-Item -ItemType Directory -Force -Path (Split-Path $stampFile) | Out-Null
    [System.IO.File]::WriteAllText($stampFile, $json, [System.Text.UTF8Encoding]::new($false))
    Write-Host "[Tobi Watch] Updated build stamp -> $ver" -ForegroundColor Cyan
}

function Build-Web {
    Write-Host "[Tobi Watch] Change detected! Rebuilding Flutter Web..." -ForegroundColor Yellow
    Push-Location $root
    & $flutter build web --no-pub
    $code = $LASTEXITCODE
    Pop-Location
    if ($code -eq 0) {
        Write-BuildStamp
        Write-Host "[Tobi Watch] Browser tabs will auto-reload shortly!" -ForegroundColor Green
    } else {
        Write-Host "[Tobi Watch] Build failed (exit $code). Waiting for next save..." -ForegroundColor Red
    }
}

$script:lastSignature = ""
function Get-SourceSignature {
    $targets = @("lib", "assets", "web", "pubspec.yaml") | ForEach-Object { Join-Path $root $_ }
    $items = foreach ($t in $targets) {
        if (Test-Path $t) {
            Get-ChildItem -Path $t -Recurse -File -ErrorAction SilentlyContinue |
                Where-Object { $_.FullName -notmatch "\\__pycache__\\" } |
                ForEach-Object { "$($_.FullName):$($_.LastWriteTimeUtc.Ticks)" }
        }
    }
    return ($items | Sort-Object) -join "|"
}

Write-Host "[Tobi Watch] Watching lib/, assets/, web/, pubspec.yaml for changes..." -ForegroundColor Cyan
if (-not (Test-Path $stampFile)) {
    Write-BuildStamp
}
$script:lastSignature = Get-SourceSignature

while ($true) {
    Start-Sleep -Seconds 2
    $sig = Get-SourceSignature
    if ($sig -ne $script:lastSignature) {
        Start-Sleep -Milliseconds 700
        $script:lastSignature = Get-SourceSignature
        Build-Web
    }
}
