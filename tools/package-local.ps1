# Package the local-only build. Never bundle credentials or cloud configuration.
param([switch]$Cloud)
$ErrorActionPreference='Stop'
. "$PSScriptRoot\env.ps1"
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$root=(Resolve-Path -LiteralPath "$PSScriptRoot\..").Path
$dist=Join-Path $root 'deliverables'
$web=Join-Path $root 'app\build\web'
$apk=Join-Path $root 'app\build\app\outputs\flutter-apk\app-release.apk'
$enc=[Text.UTF8Encoding]::new($false)
function Write-AttendifyArchive([string]$target,[string]$base,[IO.FileInfo[]]$files) {
  $temp=Join-Path $dist ('build-'+[guid]::NewGuid().ToString('N')+'.tmp')
  $archive=[IO.Compression.ZipFile]::Open($temp,[IO.Compression.ZipArchiveMode]::Create)
  try{
    foreach($file in $files){
      if(!$file.FullName.StartsWith($base+'\',[StringComparison]::OrdinalIgnoreCase)){throw 'File outside expected folder'}
      $rel=$file.FullName.Substring($base.Length+1).Replace('\','/')
      if($rel -match '(?i)(^|/)(\.env[^/]*|local\.properties|key\.properties|cloud\.json)$|\.(keystore|jks|atb|pem|pfx|dump|db|backup)$'){throw "Private file in package list: $rel"}
      $null=[IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive,$file.FullName,$rel,[IO.Compression.CompressionLevel]::Optimal)
    }
  } finally {$archive.Dispose()}
  Copy-Item -LiteralPath $temp -Destination $target -Force
  Remove-Item -LiteralPath $temp
}
Push-Location $root
try {
  if(!(Test-Path -LiteralPath $dist)){New-Item -ItemType Directory -Path $dist | Out-Null}
  $version=Get-Content -Raw -LiteralPath "$web\version.json" | ConvertFrom-Json
  if($version.version -ne '0.4.0'){throw 'Rebuild the 0.4.0 client first.'}
  $javascript=[IO.File]::ReadAllText("$web\main.dart.js")
  if($javascript -match 'sb_secret_[A-Za-z0-9_-]{12,}|sbp_[a-f0-9]{36,}|GOCSPX-[A-Za-z0-9_-]{12,}|sb_publishable_[A-Za-z0-9_-]{12,}|https://[a-z0-9-]{10,}\.supabase\.co'){throw 'Cloud credential or endpoint found in a local-only build'}
  $sdkTools=Join-Path $env:ANDROID_HOME 'build-tools\36.0.0'
  & "$env:JAVA_HOME\bin\java.exe" -jar "$sdkTools\lib\apksigner.jar" verify --verbose $apk
  if($LASTEXITCODE){throw 'APK signature verification failed'}
  $badging=& "$sdkTools\aapt2.exe" dump badging $apk
  if(!($badging -match "application-label:'attendify\.'") -or !($badging -match "versionName='0.4.0'")){throw 'Wrong APK version or branding'}
  $apkZip=[IO.Compression.ZipFile]::OpenRead($apk)
  try {
    if($badging -match 'application-debuggable'){throw 'Use the release-mode internal APK.'}
    $libs=@($apkZip.Entries | Where-Object {$_.FullName -like 'lib/*/libapp.so'})
    if(!$libs.Count){throw 'Missing compiled Android code'}
    foreach($lib in $libs){
      $reader=[IO.StreamReader]::new($lib.Open(),[Text.Encoding]::ASCII)
      try{
        $last=''
        $buf=[char[]]::new(65536)
        while(($read=$reader.Read($buf,0,$buf.Length)) -gt 0){
          $section=$last+[string]::new($buf,0,$read)
          if($section -match 'sb_secret_[A-Za-z0-9_-]{12,}|sbp_[a-f0-9]{36,}|GOCSPX-[A-Za-z0-9_-]{12,}|https://[a-z0-9-]{10,}\.supabase\.co'){throw 'Cloud credential or endpoint found in a local-only build'}
          $last=$section.Substring([Math]::Max(0,$section.Length-320))
        }
      }finally{$reader.Dispose()}
    }
  }finally{$apkZip.Dispose()}
  Copy-Item -LiteralPath $apk -Destination "$dist\Attendify.apk" -Force
  $webFiles=@(Get-ChildItem -LiteralPath $web -File -Recurse | Where-Object { $_.Name -notin @('.last_build_id','attendify.svg') -and $_.Extension -ne '.map' })
  Write-AttendifyArchive "$dist\Attendify-web.zip" $web $webFiles
  $bundle=@($webFiles)
  foreach($folder in @('app\lib','app\test','app\tool','app\assets','app\web','app\android\gradle','app\android\app\src','tools','docs')){
    $bundle+=@(Get-ChildItem -LiteralPath $folder -File -Recurse | Where-Object { $_.Name -notin @('GeneratedPluginRegistrant.java','.DS_Store','desktop.ini') -and $_.Extension -in @('.dart','.txt','.yaml','.json','.png','.jpg','.svg','.ttf','.otf','.woff2','.html','.js','.css','.gradle','.kt','.properties','.xml','.jar','.ps1','.md','.webmanifest','.ico','') })
  }
  $bundle+=@(Get-Item -LiteralPath @('README.md','PHASE-1.md','Start Attendify.cmd','app\pubspec.lock','app\pubspec.yaml','app\analysis_options.yaml','app\README.md','app\.metadata','app\android\gradlew.bat','app\android\gradlew','app\android\gradle.properties','app\android\settings.gradle.kts','app\android\build.gradle.kts','app\android\app\build.gradle.kts','.vscode\extensions.json','.vscode\launch.json','.gitignore'))
  $bundle+=@(Get-Item -LiteralPath @('vercel.json','.vercelignore','.gitattributes'))
  foreach($screen in @('Admin-sign-in.png','Android-login.png','Android-setup.png','Web-setup.png','Attendify-QR-ID.png','Attendify-QR-ID.pdf')){
    if(Test-Path -LiteralPath "$dist\$screen"){$bundle+=@(Get-Item -LiteralPath "$dist\$screen")}
  }
  Write-AttendifyArchive "$dist\Attendify-deployment.zip" $root $bundle
  foreach($path in @('Attendify-deployment.zip','Attendify-web.zip')){
    $zip=[IO.Compression.ZipFile]::OpenRead("$dist\$path")
    try{
      $prefix=if($path -eq 'Attendify-deployment.zip'){'app/build/web/'}else{''}
      foreach($required in @('index.html','main.dart.js','flutter_bootstrap.js','assets/assets/brand.png')){
        if(!$zip.GetEntry($prefix+$required)){throw "Missing web asset: $required"}
      }
      if($prefix){
        foreach($required in @('app/pubspec.lock','app/lib/main.dart','app/lib/id_card.dart','app/android/app/src/main/AndroidManifest.xml','Start Attendify.cmd','tools/serve.ps1')){
          if(!$zip.GetEntry($required)){throw "Missing release file: $required"}
        }
      }
      Write-Output "$path verified, $($zip.Entries.Count) files"
    }finally{$zip.Dispose()}
  }
  $hashes=Get-ChildItem -LiteralPath $dist -File | Where-Object {$_.Extension -in @('.png','.jpg','.pdf','.apk','.zip','.sql')} | Sort-Object Name | ForEach-Object { (Get-FileHash -LiteralPath $_.FullName).Hash+'  '+$_.Name }
  [IO.File]::WriteAllLines("$dist\SHA256SUMS.txt",[string[]]$hashes,$enc)
} finally {Pop-Location}
