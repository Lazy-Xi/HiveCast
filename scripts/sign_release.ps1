param([string]$KeyStore = (Join-Path $HOME 'hivecast-release.jks'))
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$version = & "$PSScriptRoot/package_version.ps1"
$dist = Join-Path $root 'dist'
$work = Join-Path $root 'build/release-signing'
New-Item -ItemType Directory -Force $work | Out-Null
$jar = Join-Path $root 'build/jsign-7.7.jar'
if (-not (Test-Path -LiteralPath $jar)) {
    Invoke-WebRequest 'https://github.com/ebourg/jsign/releases/download/7.7/jsign-7.7.jar' -OutFile $jar
}
if ((Get-FileHash $jar).Hash -ne '61045bff112a523422fc0a8aa90b45c3606666608ad07b180809adc25dea4db1') {
    throw 'Jsign checksum mismatch'
}
$names = foreach ($suffix in 'Android.apk','Linux-x64.run','Linux-x64.run.pem','Linux-x64.run.sig',
                             'Linux-x64.deb','Linux-x64.deb.sig','Linux-x64.rpm','Linux-x64.rpm.sig',
                             'Linux-x64.tar.gz','Linux-x64.tar.gz.sig',
                             'Windows-x64-Portable.exe','Windows-x64-Setup.exe','Windows-x64.zip') {
    $name = "HiveCast-v$version-$suffix"
    Copy-Item -LiteralPath "$dist/$name" -Destination $work -Force
    $name
}
& "$env:JAVA_HOME/bin/javac.exe" -cp $jar -d $work "$PSScriptRoot/ReleaseKey.java" "$PSScriptRoot/SignWindows.java" "$PSScriptRoot/VerifyWindows.java"
if ($LASTEXITCODE -ne 0) { throw 'Signing tool compilation failed' }
& "$env:JAVA_HOME/bin/java.exe" -cp "$work;$jar" SignWindows $KeyStore $work @names
if ($LASTEXITCODE -ne 0) { throw 'Release signing failed' }
$executables = $names | Where-Object { $_ -like '*.exe' }
& "$env:JAVA_HOME/bin/java.exe" -cp "$work;$jar" VerifyWindows "$work/HiveCast-v$version-Linux-x64.run.pem" "$work/$($executables[0])" "$work/$($executables[1])" "$work/SHA256SUMS.txt"
if ($LASTEXITCODE -ne 0) { throw 'Release verification failed' }
foreach ($name in $executables) {
    $sig = Get-AuthenticodeSignature -LiteralPath "$work/$name"
    if (!$sig.SignerCertificate -or $sig.SignerCertificate.GetCertHashString('SHA256') -ne
        '4687d061927ee21504088b7a9f6810beea7c0d081abe9fd63d4e093a916790cc' -or
        !$sig.TimeStamperCertificate -or $sig.Status -notin 'Valid','UnknownError','NotTrusted') {
        throw "Unexpected signature for $name ($($sig.StatusMessage))"
    }
}
foreach ($name in $executables) { Copy-Item -LiteralPath "$work/$name" -Destination $dist -Force }
Copy-Item -LiteralPath "$work/SHA256SUMS.txt","$work/SHA256SUMS.txt.sig" -Destination $dist -Force
