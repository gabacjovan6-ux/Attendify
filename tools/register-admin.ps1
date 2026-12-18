# Local interactive sign-up. No login password or session token is written to disk.
param([Parameter(Mandatory)][string]$Email,[Parameter(Mandatory)][string]$ProjectRef)
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$host.UI.RawUI.WindowTitle='Attendify | Create administrator login'
$cfg=Get-Content -Raw -Encoding UTF8 -LiteralPath "$env:LOCALAPPDATA\Attendify\cloud.json" | ConvertFrom-Json
if ($ProjectRef -notmatch '^[a-z]{20}$' -or $cfg.SUPABASE_URL -cne "https://$ProjectRef.supabase.co" -or $cfg.SUPABASE_PUBLISHABLE_KEY -notmatch '^sb_publishable_[a-zA-Z0-9_-]{12,256}$') {
  throw 'Check the project reference and the publishable key.'
}
if ($Email -notmatch '^[^@\s]+@[^@\s]+\.[^@\s]+$'){throw 'Missing administrator email'}
$endpoint=$cfg.SUPABASE_URL+'/auth/v1/signup?redirect_to='+[Uri]::EscapeDataString('http://127.0.0.1:8734/confirmed.html')
Write-Host 'ATTENDIFY | Create your administrator login' -ForegroundColor Cyan
Write-Host "Email    $Email"
Write-Host "Project  $ProjectRef"
Write-Host 'Choose a NEW Attendify password of at least 12 characters.'
Write-Host 'Do not use your Gmail or Supabase dashboard password.'
Write-Host 'Only the official Supabase Auth server receives your password.'
try {
  do {
    $first=Read-Host 'New Attendify password' -AsSecureString
    if($first.Length -lt 12){Write-Host 'Please enter at least 12 characters.' -ForegroundColor Yellow; $first.Dispose();continue}
    $second=Read-Host 'Repeat password' -AsSecureString
    $plain=[Net.NetworkCredential]::new('',$first).Password
    $same=$plain -ceq [Net.NetworkCredential]::new('',$second).Password
    $first.Dispose()
    $second.Dispose()
    if(!$same){Write-Host 'Passwords do not match. Try again.' -ForegroundColor Yellow; $plain=$null}
  } until ($same)
  # The confirmation only verifies email. No persistent session is left in the browser.
  $bytes=New-Object byte[] 32
  $rng=[Security.Cryptography.RandomNumberGenerator]::Create()
  try{$rng.GetBytes($bytes)}finally{$rng.Dispose()}
  $challenge=[Convert]::ToBase64String($bytes).TrimEnd('=').Replace('+','-').Replace('/','_')
  $data=@{email=$Email;password=$plain;code_challenge=$challenge;code_challenge_method='s256'} | ConvertTo-Json -Compress
  $null=Invoke-RestMethod -Method Post -Uri $endpoint -Headers @{apikey=$cfg.SUPABASE_PUBLISHABLE_KEY} -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($data)) -MaximumRedirection 0 -TimeoutSec 30
  Write-Host "Check $Email for the Supabase confirmation link. Open the link on this PC." -ForegroundColor Green
  Write-Host 'You can close this window after clicking the confirmation link.'
} catch {
  $httpStatus=if($_.Exception.Response){[int]$_.Exception.Response.StatusCode}else{0}
  Write-Host "Registration failed (HTTP $httpStatus). Check whether the address is registered, the password meets requirements, or the email limit was reached." -ForegroundColor Yellow
} finally {
  Remove-Variable first,second,plain,data -ErrorAction SilentlyContinue
}
$null=Read-Host 'Press Enter to close'
