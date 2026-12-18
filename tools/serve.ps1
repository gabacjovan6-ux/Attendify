param([int]$Port=8734,[switch]$NoBrowser,[int]$ForSeconds=0)
$ErrorActionPreference='Stop'
$webPath="$PSScriptRoot\..\app\build\web"
if (!(Test-Path -LiteralPath "$webPath\index.html")) {$webPath="$PSScriptRoot\..\site"}
$root=(Resolve-Path -LiteralPath $webPath).Path + '\'
if(!(Test-Path -LiteralPath ($root+'index.html'))){throw 'Run the web build first.'}
$address="http://127.0.0.1:$Port/"
$server=[System.Net.HttpListener]::new()
$server.Prefixes.Add($address)
$mime=@{'.html'='text/html; charset=utf-8';'.css'='text/css';'.js'='text/javascript';'.mjs'='text/javascript';'.json'='application/json';'.png'='image/png';'.ico'='image/x-icon';'.jpg'='image/jpeg';'.svg'='image/svg+xml';'.wasm'='application/wasm';'.ttf'='font/ttf';'.otf'='font/otf';'.woff2'='font/woff2';'.webmanifest'='application/manifest+json'}
$until=(Get-Date).AddSeconds($ForSeconds)
try {
 try {
   $server.Start()
 } catch [Net.HttpListenerException] {
   if ($NoBrowser) {throw}
   # A second double-click can reuse the same local dashboard.
   $version=Invoke-RestMethod -Uri ($address+'version.json') -MaximumRedirection 0 -TimeoutSec 4
   $local=Get-Content -Raw -LiteralPath ($root+'version.json') | ConvertFrom-Json
   if ($version.app_name -ne 'attendify' -or $version.version -ne $local.version) {
     throw 'A different service is using this port. Close that service first.'
   }
   Start-Process -FilePath $address
   return
 }
 Write-Output "Attendify is running at $address  Press Ctrl+C to stop."
 if (!$NoBrowser){Start-Process -FilePath $address}
 while($server.IsListening){
  $pending=$server.GetContextAsync()
  while(!$pending.Wait(250)){if($ForSeconds -gt 0 -and (Get-Date) -gt $until){return}}
  $context=$pending.Result
  $response=$context.Response
  try{
    $relative=[Uri]::UnescapeDataString($context.Request.Url.AbsolutePath).TrimStart('/')
    if(!$relative){$relative='index.html'}
    $path=[IO.Path]::GetFullPath($root+$relative)
    if(!$path.StartsWith($root,[StringComparison]::OrdinalIgnoreCase) -or $relative.Contains(':') -or !(Test-Path -LiteralPath $path -PathType Leaf)){
     $response.StatusCode=404
    }else{
     $type=$mime[[IO.Path]::GetExtension($path)]
     $response.ContentType=if($type){$type}else{'application/octet-stream'}
     $response.Headers['Cache-Control']='no-cache'
     $response.Headers['X-Content-Type-Options']='nosniff'
     $body=[IO.File]::ReadAllBytes($path)
     $response.ContentLength64=$body.Length
     if($context.Request.HttpMethod -ne 'HEAD'){$response.OutputStream.Write($body,0,$body.Length)}
    }
  }catch [System.Net.HttpListenerException] {
    # The browser cancelled its own request.
  }finally{$response.Close()}
 }
}finally{$server.Close()}
