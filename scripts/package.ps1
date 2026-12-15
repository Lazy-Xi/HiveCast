$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
Push-Location -LiteralPath $projectRoot
try {
    flutter pub get
    if ($LASTEXITCODE -ne 0) { throw 'Dependency resolution failed.' }
    flutter analyze
    if ($LASTEXITCODE -ne 0) { throw 'Analysis failed.' }
    flutter test
    if ($LASTEXITCODE -ne 0) { throw 'Tests failed.' }
    dart tool/build_web.dart
    if ($LASTEXITCODE -ne 0) { throw "Web build failed." }
    flutter build windows --release
    if ($LASTEXITCODE -ne 0) { throw 'Windows build failed.' }
    $releaseDirectory = Join-Path $projectRoot 'build\windows\x64\runner\Release'
    $distributionDirectory = Join-Path $projectRoot 'dist'
    New-Item -ItemType Directory -Force -Path $distributionDirectory | Out-Null
    $version = & "$PSScriptRoot/package_version.ps1"
    $archivePath = Join-Path $distributionDirectory "HiveCast-v$version-Windows-x64.zip"
    Compress-Archive -Path (Join-Path $releaseDirectory '*') -DestinationPath $archivePath -Force
    Get-FileHash -LiteralPath $archivePath -Algorithm SHA256
    & (Join-Path $PSScriptRoot 'package_portable.ps1') -ReleaseDirectory $releaseDirectory
    & (Join-Path $PSScriptRoot 'package_installer.ps1') -ReleaseDirectory $releaseDirectory
} finally {
    Pop-Location
}
