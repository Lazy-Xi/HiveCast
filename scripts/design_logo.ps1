param([string]$BrowserPath)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$brand = Join-Path $root 'assets/brand'
if (-not $BrowserPath) {
    foreach ($name in 'chrome.exe', 'msedge.exe') {
        $key = Get-ItemProperty "HKLM:/SOFTWARE/Microsoft/Windows/CurrentVersion/App Paths/$name" -ErrorAction SilentlyContinue
        if ($key -and (Test-Path -LiteralPath $key.'(default)')) {
            $BrowserPath = $key.'(default)'
            break
        }
    }
}
if (-not $BrowserPath) { throw 'Pass a Chromium browser executable with -BrowserPath.' }

$work = New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid()))
try {
    # Transparent shell icon with mid-tone teal for both light and dark backgrounds.
    $light = Get-Content -Raw -Encoding UTF8 -LiteralPath "$brand/hivecast.svg"
    $icon = $light.Replace('#105864', '#0B9189')
    [IO.File]::WriteAllText("$work/icon.svg", $icon)
    foreach ($name in 'hivecast-light', 'hivecast-dark', 'hivecast') {
        $source = switch ($name) {
            'hivecast-light' { "$brand/hivecast.svg" }
            'hivecast-dark'  { "$brand/hivecast-dark.svg" }
            'hivecast'       { "$work/icon.svg" }
        }
        $png = "$work/$name.png"
        $uri = [uri]::new([IO.Path]::GetFullPath($source)).AbsoluteUri
        & $BrowserPath --headless --disable-gpu --disable-extensions --disable-background-networking "--user-data-dir=$work/profile" --hide-scrollbars --default-background-color=00000000 --force-device-scale-factor=1 --window-size=1024,1024 "--screenshot=$png" $uri 2>&1 | Out-Host
        if (-not (Test-Path -LiteralPath $png)) { throw "Rendering $source failed." }
        Copy-Item -LiteralPath $png -Destination "$brand/$name.png" -Force
    }
    & "$PSScriptRoot/build_icons.ps1"
} finally {
    $tempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')
    if ($work.Parent.FullName.TrimEnd('\') -eq $tempRoot) {
        Remove-Item -Recurse -Force -LiteralPath $work.FullName
    }
}
