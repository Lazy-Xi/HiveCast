param(
    [string]$ReleaseDirectory = (Join-Path $PSScriptRoot '..\build\windows\x64\runner\Release'),
    [string]$Compiler = $env:ISCC
)
$ErrorActionPreference = 'Stop'
$release = (Resolve-Path -LiteralPath $ReleaseDirectory).Path
$version = & "$PSScriptRoot/package_version.ps1"
$exe = Get-Item -LiteralPath (Join-Path $release 'hivecast.exe')
if ($exe.VersionInfo.FileVersion -ne $version) { throw 'Windows Release version does not match pubspec.yaml' }
if (-not $Compiler) {
    $Compiler = (Get-Command ISCC.exe -ErrorAction SilentlyContinue).Source
    if (-not $Compiler) {
        $Compiler = @(
            "$env:LOCALAPPDATA\Programs\Inno Setup 7\ISCC.exe"
            "$env:ProgramFiles\Inno Setup 7\ISCC.exe"
            "${env:ProgramFiles(x86)}\Inno Setup 7\ISCC.exe"
        ) | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
    }
}
if (-not $Compiler) { throw 'Install Inno Setup 7 or set ISCC to the full path of ISCC.exe.' }
$dist = Join-Path (Split-Path $PSScriptRoot -Parent) 'dist'
$base = "HiveCast-v$version-Windows-x64-Setup"
& $Compiler "/O$dist" "/F$base" "/DReleaseDir=$release" "/DAppVer=$version" "$PSScriptRoot/hivecast.iss"
if ($LASTEXITCODE -ne 0) { throw 'Windows installer build failed.' }
Get-FileHash -LiteralPath "$dist/$base.exe" -Algorithm SHA256
