param(
 [ValidateSet('setup','doctor','test','chrome','android','build-web','build-apk','build-all')]
 [string]$Task='doctor',
 [switch]$Cloud,
 [switch]$Internal,
 [string]$Device=''
)
$ErrorActionPreference='Stop'
. "$PSScriptRoot\env.ps1"
$settings=Join-Path $env:LOCALAPPDATA 'Attendify\cloud.json'
if($Task -eq 'setup'){
 $url=(Read-Host 'Supabase project URL (https://YOUR_REF.supabase.co)').Trim().TrimEnd('/')
 $publishable=(Read-Host 'Publishable key beginning sb_publishable_').Trim()
 if ($url -notmatch '^https://[a-z0-9-]+\.supabase\.co$' -or $publishable -notmatch '^sb_publishable_[a-zA-Z0-9_-]+$') {
    throw 'Use the project HTTPS URL and a publishable key. Never use a secret key.'
 }
 New-Item -ItemType Directory -Force -Path (Split-Path $settings) | Out-Null
 $json=@{SUPABASE_URL=$url;SUPABASE_PUBLISHABLE_KEY=$publishable}|ConvertTo-Json
 [IO.File]::WriteAllText($settings,$json,[Text.UTF8Encoding]::new($false))
 Write-Output "Saved public configuration to $settings. Use -Cloud when building or running."
 return
}
$defines=@()
if($Cloud){
 if(!(Test-Path -LiteralPath $settings)){throw 'Run setup first to configure the shared project.'}
 $defines=@("--dart-define-from-file=$settings")
}
function Invoke-AttendifyFlutter([string[]]$Arguments){
 & flutter @Arguments
 if($LASTEXITCODE){throw "Flutter failed during $($Arguments[0]). Read the error above."}
}
Push-Location "$PSScriptRoot\..\app"
try {
 if($Task -eq 'doctor'){
    & flutter doctor -v
    & flutter devices
    return
 }
 Invoke-AttendifyFlutter @('pub','get','--enforce-lockfile')
 switch ($Task){
  'test' {
    Invoke-AttendifyFlutter @('analyze','--no-pub')
    Invoke-AttendifyFlutter @('test','--no-pub','-r','expanded')
  }
  'chrome' { Invoke-AttendifyFlutter (@('run','-d','chrome','--web-port=8740')+$defines) }
  'android' {
    $params=@('run')
    if($Device){$params+=@('-d',$Device)}
    Invoke-AttendifyFlutter ($params+$defines)
  }
 }
 if($Task -in 'build-web','build-all'){
    Invoke-AttendifyFlutter (@('build','web','--release','--no-web-resources-cdn','--no-wasm-dry-run')+$defines)
 }
 if($Task -in 'build-apk','build-all'){
    if($Internal){
      # Local installation only. Keep production upload credentials separate.
      if ($env:ATTENDIFY_UPLOAD_STORE -or $env:ATTENDIFY_UPLOAD_ALIAS -or $env:ATTENDIFY_STORE_PASSWORD -or $env:ATTENDIFY_KEY_PASSWORD) {
        throw 'Use an environment without production keys for an internal build.'
      }
      $debugStore=Join-Path $env:USERPROFILE '.android\debug.keystore'
      if(!(Test-Path -LiteralPath $debugStore)){throw 'Build the Android debug APK once to initialize the SDK debug certificate.'}
      try {
        $env:ATTENDIFY_UPLOAD_STORE=$debugStore
        $env:ATTENDIFY_UPLOAD_ALIAS='androiddebugkey'
        $env:ATTENDIFY_STORE_PASSWORD='android'
        $env:ATTENDIFY_KEY_PASSWORD='android'
        Invoke-AttendifyFlutter (@('build','apk','--release')+$defines)
      } finally {
        Remove-Item Env:ATTENDIFY_UPLOAD_STORE,Env:ATTENDIFY_UPLOAD_ALIAS,Env:ATTENDIFY_STORE_PASSWORD,Env:ATTENDIFY_KEY_PASSWORD -ErrorAction SilentlyContinue
      }
    } else {
      Invoke-AttendifyFlutter (@('build','apk','--debug')+$defines)
    }
 }
} finally {Pop-Location}
