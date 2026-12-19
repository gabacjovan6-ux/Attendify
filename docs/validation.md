> **Note:** Database, sender and Drive test scripts belong to the previous cloud-enabled build and have been removed. For the local-only build, run `flutter analyze --no-pub` and `flutter test --no-pub` in `app/`, then rebuild and stage the web app.

# Attendify verification

[Start guide](../README.md) · [Windows test commands](windows.md) · [Shared database procedure](cloud.md)

## Release 0.4.0

[Timed attendance tests](../app/test/timed_test.dart) cover Manila midnight, the exact late and closing boundaries, duplicates, rates and reports. The [phone test](../app/test/mobile_flows_test.dart) opens the time picker, toggles the cutoff and saves a session with mail disabled.

The [database test](../supabase/tests/acceptance.sql) exercises timer closure, a queued scan, a correction, email preference, issuer access, no duplicate claims and reopening. The [sender test](../tools/test-absence.js) runs with simulated Google services. It checks trigger replacement, single-address validation, exhausted quota, sending errors, wrong-account denial and preservation of the Drive job. No student email is needed to run these tests.

Migration 004 adds one protected table and one admin-only RPC. The hosted project has 18 protected tables. The timer job executes every minute. See [sender setup](absence-emails.md) for the separate Google authorization and operational checks.

## Original project checks on December 18, 2026

All three migrations were applied to the Attendify project in the Singapore region. Supabase Auth confirmed the administrator's email and the class was provisioned once. The initial roster, subjects and meetings were empty. The first user sign-in and a device sync were observed. Public signup is disabled. The classes endpoint returned HTTP 401 without an authenticated session. All 17 application tables had RLS enabled, no anonymous reads or direct authenticated writes. The four public RPC functions denied anonymous execution.

The live institution uses `Asia/Manila`. A read-only SQL check and a matching client test gave December 31, 2026 at 15:59:59 UTC and January 1, 2027 at 16:00:00 UTC. Instants are stored in UTC. The attendance day, session entry and display use Philippine time. Both clients embed the same public project configuration.

## Release 0.3.1

The live [Vercel site](https://attendify-eight-roan.vercel.app/) displayed the first-run privacy screen in a fresh Chrome profile. The index, version, confirmation page, JavaScript, Inter font and Chromium CanvasKit binary matched the local web build. Supabase accepted the declared URL settings. Authorization requests for production, Android and the local launcher redirected to Google with the expected Supabase callback. These checks stop before signing into a personal account. The unauthenticated class endpoint returned 401.

All 32 Flutter tests passed and static analysis reported no issues. The [fictional card preview](../deliverables/Attendify-QR-ID.png) uses the same typographic layout as the [sample PDF](../deliverables/Attendify-QR-ID.pdf). The preview test checks the QR image against the fixture before saving.

## Previous validation on 0.3.0

| Check | Evidence and scope |
| --- | --- |
| Flutter | Static analysis completed with no issues. All 30 standard tests passed. [Workspace tests](../app/test/project_test.dart) cover setup, project isolation, rejecting secret keys, registered Gmail login with simulated Auth and class responses, OAuth return URLs, SQL downloads and per-class Drive bundles. [First-run and export tests](../app/test/mobile_flows_test.dart) cover the agreement, camera prompt, searchable student reports, batch selection, cancellation before code retrieval, a revocation during confirmation, changed student details, ZIP filenames and CR80 PDF size. [Application tests](../app/test/attendify_test.dart) and [SQLite tests](../app/test/sqlite_test.dart) cover QR image margins and density, the fictional roster, duplicate and invalid cards, frozen enrollment, corrections, closure, reopening, attendance rates, persistence, retry handling, exports and phone/desktop layouts. |
| PostgreSQL 17 | Applied all three [migrations](../supabase/migrations/) to a disposable server on localhost with a test substitute for Supabase Auth. [SQL acceptance tests](../supabase/tests/acceptance.sql) checked database permissions, admin provisioning, class scope, uniqueness, event replay and attendance transitions. All 17 application tables had RLS enabled. Anonymous execution was denied for all four public app functions. |
| Two clients | [Client round-trip test](../app/tool/db_roundtrip_test.dart) created two independent stores using the Flutter repository and PostgreSQL. The class started empty. The test imported two students, enrolled them, issued cards, queued a meeting, a scan and closure while disconnected, then reloaded the queue and sent it. Replaying the scan left two total records, one present and one absent. A correction from the other client changed the absence to excused and the original client read it back. This test uses a direct SQL adapter and a test identity in place of hosted Auth and HTTP. |
| Android | Installed the final preconfigured APK on a fresh Android 15 emulator, verified the notice and optional camera prompt, and reached the username login. The configurable variant also passed workspace setup, both SQL download buttons and the system intent resolver for the Google callback. |
| Web | Tested workspace setup in local Chrome, including a 390-pixel viewport. Checked the preconfigured sign-in screen in an isolated Chrome profile with the live provider settings and no stored session. |
| Google Drive | [Drive simulation](../tools/test-drive.js) passed with in-memory services. Verified single-file updates, repeating a schedule, excluding credentials, cleanup, and denial of wrong-account, shared, moved, deleted and incomplete responses. Run `node tools/test-drive.js` with Node.js. |

The live provider settings showed both Google and email enabled, with public registration disabled. Web and Android authorization requests each returned a redirect to Google with the registered Web client ID and Supabase callback. After the owner signed in through Google, a read-only check confirmed both identities belonged to the same verified account, with one assigned class and a subsequent device sync. Simultaneous login on two physical devices has not been tested.

The original web client stayed first when the second client ID for Apps Script was registered. On December 18, 2026, Supabase recorded a new device sync at 10:10:55 AM Manila time. The owner confirmed both the initial file in My Drive and the “Schedule active” log from the installer. This verified initial setup. Subsequent unattended runs can be checked in Apps Script under **Executions**.

## Historical evidence from 0.2.0

The following checks used a fictional class in the previous build. These screenshots are separate from the current release.

| Check | Evidence and scope |
| --- | --- |
| Android | Installed the debug APK on a fresh Android 15 x86_64 emulator. In airplane mode the virtual rear camera presented Kai Domingo’s card from the PNG ZIP downloaded in Chrome. Attendance increased from 24 to 25 of 35. A repeat scan preserved the count and the original 9:24 PM time. After a full emulator reboot in airplane mode the dashboard still showed 25 present. |
| Web | Built the Flutter web release, served it over local HTTP and checked the dashboard in Chrome at desktop and narrow browser sizes. |
| ID downloads | Saved Amara Flores’s PNG, JPG and CR80 PDF through Chrome and the Android file picker. In Chrome, cancelled a batch, then downloaded both 36-card ZIPs and the four-page A4 PDF. All 72 archived images passed the student number, QR pattern, white margin, dimensions and density checks. The PDFs passed the page size and embedded font checks. Rendered the A4 sheets in Windows. [Repeat these checks](#check-the-downloaded-id-cards). |
| Reports and packaging | Downloaded the subject summary as CSV, XLSX and PDF in Chrome. The preview and files agreed on 301 present, 41 absent and 10 excused across ten closed meetings. Verified five filtered worksheets and rendered all three PDF pages in Windows. Checked the packaged web ZIP and verified the Android APK signature. The production Gradle task also rejected a build with missing signing credentials. |

To rerun the tests on the prepared Windows computer, open PowerShell in the project folder.

```powershell
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\tools\attendify.ps1 test
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\tools\test-db.ps1 -WithClient
```

The second command creates and shuts down its own password-protected temporary database. It never takes a hosted database URL. Only use `supabase/tests` in that isolated environment.

## Check the downloaded ID cards

This optional exercise uses the old 0.2.0 demo archive in a separate browser profile. Keep the original demo codes and student numbers. These checks use only the built-in fictional class.

1. In **QR generator → One student**, select **Amara Flores · 26-1001**. Download **PNG**, **JPG** and **PDF**.
2. Choose **Multiple students → All active**. Confirm that 36 students are selected. Download **PNG ZIP**, **JPG ZIP** and **Print A4 PDF**, confirming each export. Save all six files in one empty folder with their original filenames.
3. Open PowerShell at the project root on the prepared PC. Enter the folder path when prompted. Use the date printed in the ZIP filenames.

```powershell
$env:ATTENDIFY_CARD_DOWNLOADS = (Resolve-Path -LiteralPath (Read-Host 'Folder with the six downloads')).Path
$env:ATTENDIFY_CARD_DATE = Read-Host 'Export date (YYYY-MM-DD)'
$env:PATH = "$env:USERPROFILE\develop\mingit\cmd;$env:USERPROFILE\develop\flutter\bin;$env:PATH"
Push-Location .\app
try {
  flutter test --no-pub -r expanded tool/verify_downloads_test.dart
} finally {
  Pop-Location
}
```

The [download tests](../app/tool/verify_downloads_test.dart) check the filenames, both ZIPs, the single CR80 page and four A4 pages with embedded fonts. The [image checks](../app/tool/card_checks.dart) compare each QR pattern with the expected demo token, inspect the four-module white margin and verify 638 × 1011 pixels at 300 DPI. They read the downloaded files without changing them. For the camera test, extract `Attendify_26-1025.png` from the PNG ZIP and scan with the corresponding active roster on the old isolated demo.

## Before a school pilot

- [ ] Verify Google and password login for the same assigned account, plus Drive permissions, a scheduled update and manual stopping on an approved test class.

- [ ] Complete the [shared database test](cloud.md#4-patunayan-ang-sync) with a test Supabase project and two separate devices. Confirm access denial for a second class, an unassigned account and a revoked administrator.
- [ ] Scan a card actually downloaded from the web app on a physical Android phone. Check camera denial, grant and retry, low light, rotation, a printed card, an expired or regenerated QR, a student outside the roster and a duplicate. Verify manual entry with an audit reason.
- [ ] Keep Android offline through a reboot. Sync after reconnecting. In a second run, close the session elsewhere before the pending scan reaches the server. Check conflict review, archived proposals and corrections. Verify the 24-hour stale-roster warning.
- [ ] Try a CSV with a repeated number, a malformed email and a valid batch. Inspect the preview, import and export. Archive and restore a student. Check that past attendance remains available.
- [ ] Compare the seven report types against closed rosters with both excused-rate options. Check actual downloads on Android and web. Open the five-sheet workbook in Excel, inspect page breaks and charts in a PDF viewer, extract a bulk ZIP and scan the printed sheet. File-generation tests do not cover every viewer, download dialog or printer.
- [ ] Run an encrypted backup and restore on a second test phone. Verify wrong-password rejection, the same-account restriction, recovery of queued records and a separate hosted database restore drill.
- [ ] Review consent, authorized roles, device locks, audit and export retention, accessibility, expected class size and security requirements with the school. The client currently pulls a full class snapshot and the latest 500 audit entries. Test performance with a semester of fictional data.
- [ ] Use protected Android release credentials, verify the signed release and test the HTTPS deployment. The public website is live. Store distribution remains separate.

## Packaged checksums

The [release manifest](https://github.com/gabacjovan6-ux/Attendify/releases/download/v0.4.0/SHA256SUMS.txt) covers the downloadable release assets. Rebuilding can produce different bytes.
