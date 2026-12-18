$dev = Join-Path $env:USERPROFILE 'develop'
$env:PATH = "$dev\mingit\cmd;$dev\flutter\bin;$env:PATH"
if (Test-Path -LiteralPath "$dev\jdk\bin\java.exe") {
    $env:JAVA_HOME = "$dev\jdk"
    $env:PATH = "$dev\jdk\bin;$env:PATH"
}
if (Test-Path -LiteralPath "$dev\android-sdk") {
    $env:ANDROID_HOME = "$dev\android-sdk"
    $env:ANDROID_SDK_ROOT = $env:ANDROID_HOME
    $env:PATH = "$dev\android-sdk\platform-tools;$env:PATH"
}
$env:FLUTTER_SUPPRESS_ANALYTICS = 'true'
