param(
    [switch]$SkipBuild,
    [switch]$SignLinux,
    [string]$KeyStore = (Join-Path $HOME 'hivecast-release.jks')
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
Push-Location $root
try {
    if (-not $SkipBuild) {
        dart tool/build_web.dart
        if ($LASTEXITCODE -ne 0) { throw "Web build failed." }
        flutter build apk --release
        if ($LASTEXITCODE -ne 0) { throw "Android build failed ($LASTEXITCODE)" }
    }
    $version = & "$PSScriptRoot/package_version.ps1"
    $sdk = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } else { $env:ANDROID_SDK_ROOT }
    $tools = Get-ChildItem "$sdk/build-tools/*/lib/apksigner.jar" |
        Where-Object { $_.Directory.Parent.Name -match '^\d+\.\d+\.\d+$' } |
        Sort-Object { [version]$_.Directory.Parent.Name } -Descending | Select-Object -First 1
    if (-not $tools) { throw 'Android build-tools apksigner not found' }
    $java = Join-Path $env:JAVA_HOME 'bin/java.exe'
    $apk = 'build/app/outputs/apk/release/app-release-unsigned.apk'
    $aapt = Join-Path $tools.Directory.Parent.FullName 'aapt.exe'
    $manifest = & $aapt dump badging $apk | Select-Object -First 1
    if ($manifest -notmatch "name='icu.lazyxi.hivecast' versionCode='(\d+)' versionName='([^']+)'" -or
        "$($Matches[2])+$($Matches[1])" -ne $version) { throw 'Unexpected APK version or application ID' }
    $null = New-Item -ItemType Directory -Path dist -Force
    $signed = "build/HiveCast-v$version-Android.apk"
    $inputs = @($KeyStore, $apk, $signed)
    if ($SignLinux) {
        foreach ($ext in 'run','deb','rpm','tar.gz') {
            $inputs += "dist/HiveCast-v$version-Linux-x64.$ext"
        }
    }
    $classes = Join-Path $root 'build/android-signing'
    & "$env:JAVA_HOME/bin/javac.exe" -cp $tools.FullName -d $classes scripts/ReleaseKey.java scripts/SignRelease.java
    if ($LASTEXITCODE -ne 0) { throw 'Signing tool compilation failed' }
    & $java -cp "$classes;$($tools.FullName)" SignRelease @inputs
    if ($LASTEXITCODE -ne 0) { throw 'Signing failed' }
    $result = & $java -jar $tools.FullName verify --verbose --print-certs $signed
    if ($LASTEXITCODE -ne 0) { throw 'APK signature verification failed' }
    $result | Select-String 'certificate SHA-256 digest|Verified using v[23] scheme'
    Copy-Item -LiteralPath $signed -Destination dist -Force
    Get-FileHash -LiteralPath "dist/HiveCast-v$version-Android.apk" -Algorithm SHA256
} finally {
    Pop-Location
}
