param(
    [string]$Executable
)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
if (-not $Executable) {
    $version = & "$PSScriptRoot/package_version.ps1"
    $Executable = Join-Path $projectRoot "dist/HiveCast-v$version-Windows-x64.exe"
}
$releaseDirectory = Join-Path $projectRoot 'build\windows\x64\runner\Release'
$payload = Join-Path $projectRoot 'build\portable\payload.bin'
$identity = (Get-FileHash -LiteralPath $payload -Algorithm SHA256).Hash.ToLowerInvariant()
$cache = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) "HiveCast\portable\$identity"
$executablePath = (Resolve-Path -LiteralPath $Executable).Path
function Invoke-Extraction {
    $process = Start-Process -FilePath $executablePath -ArgumentList '--hivecast-extract-only' -PassThru -WindowStyle Hidden
    if (-not $process.WaitForExit(120000)) { throw 'Portable extraction timed out.' }
    if ($process.ExitCode -ne 0) { throw "Portable extraction failed: $($process.ExitCode)" }
}
Invoke-Extraction
$files = @(Get-ChildItem -LiteralPath $releaseDirectory -File -Recurse)
foreach ($file in $files) {
    $relative = $file.FullName.Substring($releaseDirectory.Length).TrimStart('\')
    $extracted = Join-Path $cache $relative
    if (-not (Test-Path -LiteralPath $extracted)) { throw "Missing extracted file: $relative" }
    if ((Get-FileHash -LiteralPath $file.FullName).Hash -ne (Get-FileHash -LiteralPath $extracted).Hash) {
        throw "Extracted file differs: $relative"
    }
}
$actualFiles = @(Get-ChildItem -LiteralPath $cache -File -Recurse -Force)
if ($actualFiles.Count -ne $files.Count + 1) { throw 'Unexpected files in extraction cache.' }
$marker = Join-Path $cache '.complete'
$before = (Get-Item -LiteralPath $marker -Force).LastWriteTimeUtc
Invoke-Extraction
if ((Get-Item -LiteralPath $marker -Force).LastWriteTimeUtc -ne $before) {
    throw 'Second launch did not reuse the completed cache.'
}
Write-Output "Verified $($files.Count) extracted files by SHA256; second launch reused cache: $cache"
