> **Note:** Database sync and Drive/absence-email tools from the previous cloud-enabled build are no longer part of the local-only app.

# Windows 11 at VS Code

[Simulan ang Attendify](../README.md) · [Supabase setup](cloud.md) · [Tests](validation.md)

## Halimbawa ng Windows setup

Sa build PC, naka-install ang VS Code, Flutter at Dart extensions, Flutter 3.50.3 kasama ang Dart 3.14.3, portable Git, JDK 21, Android SDK at Android 15 emulator. Nasa `%USERPROFILE%\develop` ang portable tools. Hindi kailangan ng Android Studio para gamitin ang kasamang commands. Walang permanenteng pagbabago sa system PATH na kailangan ng project scripts.

1. Sa VS Code, buksan ang **File → Open Folder** at piliin ang `%USERPROFILE%\OneDrive\Documents\VS CODE\ATTENDIFY`.
2. Kung hahanapin ng Flutter extension ang SDK, piliin ang **Locate SDK** at ituro sa `%USERPROFILE%\develop\flutter`. Ang **Run and Debug** menu ay may launch configuration para sa Chrome o sa napiling device. Gamit nito ang local public settings sa `%LOCALAPPDATA%\Attendify\cloud.json`. Kailangan ng `setup` sa bagong PC.
3. Sa **Terminal → New Terminal**, piliin ang PowerShell. Simulan dito ang mga command sa guide.

```powershell
Set-Location -LiteralPath (Join-Path $env:USERPROFILE "OneDrive\Documents\VS CODE\ATTENDIFY")
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\tools\attendify.ps1 doctor
```

Ipinapakita ng `doctor` ang SDK at devices. Ang Visual Studio desktop workload ay para sa Windows desktop builds. Android at Chrome ang targets dito. Ang `-ExecutionPolicy RemoteSigned` sa examples ay para sa PowerShell process na ito lang. Basahin muna ang mga script sa [tools](../tools/) bago patakbuhin.

## Browser

Para tumakbo agad ang kasalukuyang build, i-double-click ang [Start Attendify.cmd](../Start%20Attendify.cmd). Para mag-edit at mag-debug sa Chrome, gamitin ito.

```powershell
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\tools\attendify.ps1 chrome
```

Iba ang browser storage ng development port 8740 sa launcher port 8734. Ikonekta ang parehong project sa parehong browser origin at idagdag ang ginagamit na return URL sa Supabase para sa Google sign-in. Pindutin ang `r` sa Flutter terminal para sa hot reload o `q` para ihinto.

## Android emulator

Sa unang terminal, ilunsad ang kasamang **AttendifyTest** virtual device. Gumagamit ng emulated camera ang command. Gamitin ang manual attendance sa test class kapag walang camera input.

```powershell
& "$env:USERPROFILE\develop\android-sdk\emulator\emulator.exe" -avd AttendifyTest -port 5580 -no-snapshot -camera-back emulated
```

Hintaying mag-boot. Sa pangalawang terminal sa project folder, gamitin ang susunod na command. I-close ang emulator window kapag tapos na. Kung hindi available ang port, i-check ang actual device ID sa `doctor` at palitan ang `emulator-5580`.

```powershell
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\tools\attendify.ps1 android -Device emulator-5580
```

Gamitin ang assigned account sa emulator. Para sa unconfigured build, ibigay muna ang public settings. Nasa [Android emulator documentation](https://developer.android.com/studio/run/emulator-commandline) ang ibang camera options.

## Android phone

1. Sa sarili mong test phone, sundin ang [Android device setup](https://developer.android.com/studio/run/device) para i-enable ang Developer options at USB debugging. Gumamit ng data cable. I-approve ang USB prompt para sa trusted computer lang.
2. Sa project terminal, alamin ang serial. Dapat **device** ang status. Kapag **unauthorized**, i-unlock ang phone at i-check ang prompt.

```powershell
$adb = "$env:USERPROFILE\develop\android-sdk\platform-tools\adb.exe"
& $adb devices
```

3. Ipasok ang eksaktong serial kapag tinanong. Ang unang install command ay para sa kasamang internal build.

```powershell
$serial = Read-Host 'Android device serial'
# Save the release APK in deliverables first.
& $adb -s $serial install -r .\deliverables\Attendify.apk
```

4. Sa phone, mag-sign in at payagan ang camera kung gagamit ng QR. Para sa build na ginawa mo mismo, halimbawa pagkatapos ng `build-all -Cloud`, ito ang gamitin sa parehong terminal.

```powershell
& $adb -s $serial install -r .\app\build\app\outputs\flutter-apk\app-debug.apk
```

Pareho ang application ID ng test builds. Pinapalitan ng `-r` ang dati mong build. I-sync at i-backup muna ang pending data. Huwag mag-uninstall o mag-clear ng data para lang ayusin ang signature mismatch. Mawawala ang private local database at device key. Patayin ang USB debugging pagkatapos ng testing kung hindi na kailangan.

## I-build at i-test

Ang project helper ay nagse-set ng SDK paths para sa process, pumapasok sa `app`, at nagpapatakbo ng `flutter pub get --enforce-lockfile` bago mag-test o mag-build. Kailangan ng internet para sa unang package download. Patakbuhin ang kailangan mong command.

```powershell
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\tools\attendify.ps1 test
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\tools\test-db.ps1 -WithClient
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\tools\attendify.ps1 build-web
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\tools\attendify.ps1 build-apk
```

| Task | Resulta |
| --- | --- |
| `test` | Flutter analysis, unit, storage at widget tests |
| `test-db.ps1 -WithClient` | Temporary PostgreSQL sa loopback, SQL checks at client sync integration. Inaalis ng script ang sarili nitong temporary database pagkatapos. |
| `build-web` | Web release sa `app\build\web` |
| `build-apk` | Android debug build sa `app\build\app\outputs\flutter-apk\app-debug.apk` |
| `build-all` | Web at Android na may first-run setup. Gamitin ang `-Cloud` pagkatapos ng `setup` para sa preconfigured build. Gamitin ang `-Internal` para sa release-mode APK na may lokal na test signature. |

### Web deployment

I-test muna ang sign-in sa local launcher. I-deploy ang **nilalaman lang ng `app\build\web`** sa root ng isang approved HTTPS static host. Dapat direktang nasa root ang `index.html` katabi ng `assets`, `canvaskit` at bootstrap files. Panatilihin ang folder structure at tamang MIME types para sa JavaScript at WebAssembly. Kapag subfolder ang target, i-configure muna ang Flutter base href. Huwag i-upload ang project root, private SQL o backups. Kasama sa web assets ang downloadable public SQL templates. Tingnan ang [Flutter web deployment guide](https://docs.flutter.dev/deployment/web). I-check ang sign-in, camera permission, downloads at sign-out sa deployed origin. Walang public site na na-deploy sa setup na ito.

### Android release signing

Ang [APK sa GitHub Releases](https://github.com/gabacjovan6-ux/Attendify/releases/download/v0.3.1/Attendify.apk) ay release-mode build na may SDK debug certificate para sa internal installation. Ang default na `build-apk` ay debug build. Ang `build-apk -Internal` ay para sa parehong release mode na may test signature. Para sa release, kailangang hawak ng app owner ang signing key at may ligtas na backup nito. I-set mula sa protected release environment ang `ATTENDIFY_UPLOAD_STORE` (absolute keystore path), `ATTENDIFY_UPLOAD_ALIAS`, `ATTENDIFY_STORE_PASSWORD` at `ATTENDIFY_KEY_PASSWORD`. Panatilihing wala sa source, OneDrive, terminal history at chat ang key at passwords. Bago magpublish, i-review ang application ID, version at [Flutter Android release instructions](https://docs.flutter.dev/deployment/android).

Sa release machine na may credentials at optional na preconfigured project, puwedeng gamitin ang sumusunod mula sa root sa PowerShell na pinapayagang mag-load ng local scripts.

```powershell
. .\tools\env.ps1
Set-Location .\app
flutter pub get --enforce-lockfile
flutter build appbundle --release
```

I-check ang release signature, install at real-device behavior bago i-distribute. Walang production signing key na ginawa o isinama rito.

## Kung lilipat sa bagong PC

1. I-install ang [Git for Windows](https://git-scm.com/download/win) at [VS Code](https://code.visualstudio.com/). I-install ang Flutter extension gamit ang `code --install-extension Dart-Code.flutter`. Kasama nito ang Dart extension. Tingnan ang [VS Code guide](https://docs.flutter.dev/tools/vs-code).
2. Mula sa [Flutter archive](https://docs.flutter.dev/install/archive), kunin ang tested Windows SDK at i-extract sa `%USERPROFILE%\develop\flutter`. Kasama ang Dart. Sundin ang [manual installation](https://docs.flutter.dev/install/manual). Iwasang ihalo ang hiwalay na Dart SDK.
3. Para sa graphical SDK manager, i-install ang [Android Studio](https://developer.android.com/studio) at patakbuhin ang setup wizard. Sa SDK Manager, piliin ang Android SDK Platform 36, Build Tools 36.0.0, Platform Tools, Command-line Tools, Emulator, NDK 28.2.13676358 at CMake 3.22.1. Para sa parehong emulator, gumamit ng Android 15/API 35 x86_64 system image at pangalanang `AttendifyTest` sa Device Manager. Sundin ang [Flutter Android setup](https://docs.flutter.dev/platform-integration/android/setup). Basahin at tanggapin lang ang applicable licenses kung sang-ayon ka.
4. Ang local helper ay naghahanap ng `develop\android-sdk`, `develop\jdk` at `develop\mingit\cmd` sa user folder. Gamitin ang parehong paths o i-adjust ang [env.ps1](../tools/env.ps1) at device commands sa aktuwal na install. JDK 21 ang ginamit dito. Para sa disposable database tests lang, ilagay ang PostgreSQL 17 Windows binaries kasama ang pgcrypto sa `%USERPROFILE%\develop\attendify-pg\pgsql\bin` at katabing lib at share directories.
5. I-run ang `doctor` at `test`, saka `build-all`. Kapag wala ang `app\build\web` matapos i-copy ang source, kailangan munang mag-build bago gamitin ang launcher.

## Troubleshooting

- **Blank dashboard** — I-serve sa local launcher. Hindi puwedeng buksan ang compiled `index.html` bilang plain file. Para gumamit ng ibang port, patakbuhin ang `powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\tools\serve.ps1 -Port 8735`.
- **Camera unavailable** — Isara ang ibang camera app. Sa Android permissions o browser site settings, payagan ang camera at piliin ang **Retry camera**. Kailangan ng localhost o HTTPS sa web.
- **Walang class** — I-check ang confirmed user, admin membership at tamang project. Ang student record ay hindi login account.
- **Storage error** — Huwag mag-clear ng storage kapag may pending. I-check ang available space at backup muna. Ang server ang source ng accepted records.
- **Dependency mismatch** — I-check ang SDK at lockfile. Huwag agad mag-upgrade ng lahat. Nasa [pubspec.yaml](../app/pubspec.yaml) ang direct dependencies at nasa [lockfile](../app/pubspec.lock) ang resolved versions. Sa **Settings → Open source licenses**, makikita ang package notices. Kasama rin ang [font at icon notices](../app/assets/notices/). Ang SDK at cloud service terms ay hiwalay sa open-source package licenses.
