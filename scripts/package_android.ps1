param()
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
Push-Location $root
try {
    flutter build apk --release
    if ($LASTEXITCODE -ne 0) { throw "Android 构建失败 ($LASTEXITCODE)" }
    $apk = Join-Path $root 'build/app/outputs/flutter-apk/app-release.apk'
    $dist = New-Item -ItemType Directory -Path (Join-Path $root 'dist') -Force
    $target = Join-Path $dist.FullName 'HiveCast-Android.apk'
    Copy-Item -LiteralPath $apk -Destination $target
    Get-FileHash -LiteralPath $target -Algorithm SHA256
} finally {
    Pop-Location
}
