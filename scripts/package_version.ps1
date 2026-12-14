$pubspec = Get-Content -LiteralPath (Join-Path $PSScriptRoot '../pubspec.yaml') -Raw
if ($pubspec -notmatch '(?m)^version:\s*([0-9]+\.[0-9]+\.[0-9]+(?:-[\w.-]+)?(?:\+[0-9]+)?)\s*(?:#.*)?$') {
    throw 'Invalid or missing version in pubspec.yaml'
}
$Matches[1]
