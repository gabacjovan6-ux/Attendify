# Publish the connected build only. Vercel serves site/ without a Flutter SDK.
$ErrorActionPreference='Stop'
$root=(Resolve-Path -LiteralPath "$PSScriptRoot\..").Path
$source=Join-Path $root 'app\build\web'
$target=Join-Path $root 'site'
$config=Get-Content -LiteralPath "$env:LOCALAPPDATA\Attendify\cloud.json" -Raw | ConvertFrom-Json
$url=$config.SUPABASE_URL
$key=$config.SUPABASE_PUBLISHABLE_KEY
if ($url -notmatch '^https://[a-z0-9-]+\.supabase\.co$' -or $key -notmatch '^sb_publishable_[A-Za-z0-9_-]{12,256}$') {
  throw 'Expected public Supabase settings.'
}
$client=[IO.File]::ReadAllText("$source\main.dart.js")
if (!$client.Contains($url) -or !$client.Contains($key)) { throw 'Rebuild web with -Cloud for the correct project.' }
if ($client -match 'sb_secret_[\w-]{12,}|sbp_[a-f0-9]{36,}|GOCSPX-[\w-]{12,}|-----BEGIN (RSA )?PRIVATE KEY') {
  throw 'Unexpected credential in web client.'
}
$files=@(Get-ChildItem -LiteralPath $source -File -Recurse | Where-Object {
  $_.Name -notin @('.last_build_id','attendify.svg') -and $_.Extension -notin @('.map','.symbols','.sql')
})
$paths=@{}
foreach ($file in $files) {
  $relative=$file.FullName.Substring($source.Length+1)
  if ($relative -notmatch '^(assets\\|canvaskit\\|icons\\|index\.html$|confirmed\.html$|favicon\.png$|flutter(_bootstrap|_service_worker)?\.js$|main\.dart\.js$|manifest\.json$|version\.json$)' -or
      $relative -match '(^|\\)(\.|client_secret|cloud\.json|Attendify-class\.json)|\.(atb|keystore|jks|pem|pfx|dpapi|db|dump|backup)$') {
    throw "Unexpected build file $relative"
  }
  $paths[$relative]=$file.FullName
}
foreach ($required in @('version.json','index.html','confirmed.html','flutter_bootstrap.js','main.dart.js','canvaskit\canvaskit.wasm')) {
  if (!$paths.ContainsKey($required)) { throw "Missing $required" }
}
if (Test-Path -LiteralPath $target) {
  foreach ($old in Get-ChildItem -LiteralPath $target -File -Recurse -Force) {
    if (!$paths.ContainsKey($old.FullName.Substring($target.Length+1))) {
      throw "Review obsolete file before publishing $($old.FullName)"
    }
  }
}
foreach ($relative in $paths.Keys) {
  $out=Join-Path $target $relative
  [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($out))
  Copy-Item -LiteralPath $paths[$relative] -Destination $out -Force
}
Write-Output "Staged $($paths.Count) files for Vercel."
