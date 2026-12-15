param(
    [string]$ReleaseDirectory = (Join-Path $PSScriptRoot '..\build\windows\x64\runner\Release')
)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$releasePath = (Resolve-Path -LiteralPath $ReleaseDirectory).Path
if (-not (Test-Path -LiteralPath (Join-Path $releasePath 'hivecast.exe'))) {
    throw 'Build the Windows Release application first.'
}
$buildDirectory = Join-Path $projectRoot 'build\portable'
$payloadPath = Join-Path $buildDirectory 'payload.bin'
$distributionDirectory = Join-Path $projectRoot 'dist'
New-Item -ItemType Directory -Force -Path $buildDirectory, $distributionDirectory | Out-Null
# Reuse Flutter's selected Visual Studio generator and instance.
$flutterCache = Get-Content (Join-Path $projectRoot 'build\windows\x64\CMakeCache.txt')
$generator = ($flutterCache | Select-String '^CMAKE_GENERATOR:INTERNAL=(.+)$').Matches.Groups[1].Value
$instance = ($flutterCache | Select-String '^CMAKE_GENERATOR_INSTANCE:INTERNAL=(.+)$').Matches.Groups[1].Value
if (-not $generator -or -not $instance) { throw 'Cannot locate the Flutter Visual Studio toolchain.' }
& cmake -S (Join-Path $PSScriptRoot 'portable') -B $buildDirectory -G $generator -A x64 "-DCMAKE_GENERATOR_INSTANCE=$instance"
if ($LASTEXITCODE -ne 0) { throw 'Portable launcher configuration failed.' }
& cmake --build $buildDirectory --config Release --target payload_packer
if ($LASTEXITCODE -ne 0) { throw 'Payload packer build failed.' }
& (Join-Path $buildDirectory 'Release\payload_packer.exe') $releasePath $payloadPath
if ($LASTEXITCODE -ne 0) { throw 'Payload compression failed.' }
$version = (Get-Item -LiteralPath (Join-Path $releasePath 'hivecast.exe')).VersionInfo
$versionParts = $version.FileMajorPart, $version.FileMinorPart, $version.FileBuildPart, $version.FilePrivatePart
& cmake -S (Join-Path $PSScriptRoot 'portable') -B $buildDirectory "-DPAYLOAD_FILE=$payloadPath" `
    "-DAPP_VERSION=$($version.FileVersion)" "-DAPP_VERSION_PARTS=$($versionParts -join ',')"
if ($LASTEXITCODE -ne 0) { throw 'Portable payload configuration failed.' }
& cmake --build $buildDirectory --config Release --target HiveCast
if ($LASTEXITCODE -ne 0) { throw 'Portable launcher build failed.' }
$packageVersion = & "$PSScriptRoot/package_version.ps1"
$destination = Join-Path $distributionDirectory "HiveCast-v$packageVersion-Windows-x64-Portable.exe"
Copy-Item -LiteralPath (Join-Path $buildDirectory 'Release\HiveCast.exe') -Destination $destination -Force
Get-FileHash -LiteralPath $destination -Algorithm SHA256
