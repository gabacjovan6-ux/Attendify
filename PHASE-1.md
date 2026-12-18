# Attendify design archive

This is the original Phase 1 prototype. For the working app, database and current instructions, use [Start here](README.md).

**Phase 1 · System architecture and interface design**

Attendify helps a class president record attendance across subjects. The Android app will scan cards and keep working without a connection. The responsive web dashboard will manage the class and prepare reports. Both will use the same Flutter project and Supabase database.

This folder contains the design and an **interactive example**. It uses fictional records in memory, a fixed class date of December 17, 2026 and a simulated clock. Refresh to reset. Keep real names, email addresses, QR cards and credentials out of it.

**Quick look** · [Desktop screenshot](docs/dashboard-desktop.png) · [Phone screenshot](docs/dashboard-phone.png) · [Database diagram](docs/relationships.svg)

## Open the design on Windows 11

1. In VS Code, open **File → Open Folder** and select `%USERPROFILE%\OneDrive\Documents\VS CODE\ATTENDIFY`.
2. Choose **Terminal → New Terminal**. Make sure the terminal says **PowerShell**.
3. Copy these two lines and press Enter. The first selects the project directory. The second opens the dashboard in your default browser. Chrome and Edge are suitable.

```powershell
Set-Location -LiteralPath (Join-Path $env:USERPROFILE "OneDrive\Documents\VS CODE\ATTENDIFY")
Start-Process -FilePath '.\docs\preview\index.html'
```

For a phone-sized view on your computer, run the next command. It opens a separate example with its own temporary records.

```powershell
Start-Process -FilePath '.\docs\preview\phone.html'
```

You can also double-click either HTML file from File Explorer. Keep the folder together. No installation, account or server is needed for this review. If icons or styles are missing, open the original HTML beside its `vendor` folder, enable JavaScript in the browser and refresh. The VS Code text editor will show the source.

## Try a meeting in three minutes

1. On **Dashboard**, find Database Management. It begins with 24 present and 11 unscanned. A student can attend several subjects today. The dashboard counts marks across meetings, so 57 present means 33 in Computer Networking plus 24 in Database Management.
2. Select **Scan QR code**. Leave Kai Domingo selected and choose **Simulate scan** twice. The first scan raises the count to 25. The second shows the original time. Try **Alix Silva** for an unenrolled student, then **Invalid code**.
3. Select **Jana Lee → Manual entry → Excused**, enter a fictional reason and save. Choose **Close session**. Confirm that only the remaining nine unscanned students become absent.
4. Open **Analytics**. Choose Database Management and switch between rates that include or exclude excused students. The earlier completed meetings for this subject also count. In **Reports**, select **Session history** to find the individual meeting.
5. In **Attendance sessions**, reopen the class with a reason. Automatic absences return to unscanned. The manual excuse remains. On a phone, the menu at the top opens extra destinations. The avatar opens Settings.
6. Select the connection badge, then **Go offline**. Return to **Scan attendance** and scan an unmarked sample. Review the pending list and choose **Reconnect**. To test a failed attempt, make another change while online, select **Simulate failure**, then **Synchronize now**.

The preview also includes sample registration, search, subject rosters, a printable sample QR card, a print view of selected report tables, editable example profile fields and activity history. Those interactions demonstrate design decisions. The browser's Print dialog is separate from the planned PDF exporter.

## Read the design

| File | What you can review |
| --- | --- |
| [Architecture](docs/architecture.md) | How a scan reaches the database, who can change it, and how a phone recovers from conflicts |
| [Entity relationship diagram](docs/relationships.svg) and [data model](docs/data-model.md) | The class, institution, roster, QR, attendance and audit relationships |
| [Screen and component guide](docs/interface.md) | Navigation, forms, design tokens, accessibility, scanner states, reports and error messages |
| [Technology review](docs/technology.md) | Candidate versions, license obligations, compatibility evidence and what still needs a build |
| [Quality plan](docs/quality.md) | Repeatable example checks, acceptance cases and the tests required before a real class uses the app |

Use **Ctrl+Shift+V** with a Markdown file open in VS Code to read it with formatted headings and tables.

## Scope and sequence

The example in `docs/preview` uses HTML, CSS and JavaScript so you can review the flows before installing a toolchain. The production client will be Flutter and Dart. No Flutter project, live authentication, SQL migration, real camera access, durable SQLite queue, cloud service, secure QR issuance, backup or production report exporter is installed here. No data has been published.

The supplied brief stops during the Phase 2 heading. This is a proposed sequence for the remaining work.

| Stage | What will be built | Evidence before moving on |
| --- | --- | --- |
| 2 · Windows setup | Git, Flutter with Dart, Android Studio and SDK, VS Code extensions, Flutter project, local configuration and package lock | `flutter doctor -v`, a starter screen on Android and Chrome, and resolved packages |
| 3 · Access and data | Supabase development project, migrations, scoped roles, stored procedures, audit history, local schema and fixtures | Cross-class access denied, constraints and rollback tested |
| 4 · Class administration | Student import with preview, enrollment, archive/restore, subjects and protected QR card generation | Duplicate imports rejected, revoked cards refused, printable samples decoded |
| 5 · Attendance | Sessions, camera, local writes, retry queue and conflict review | Airplane-mode restart, duplicate, closure and two-device tests on hardware |
| 6 · Reporting and recovery | Analytics, exports, settings, backup and restore | Totals agree in all formats and a recovery drill succeeds |
| 7 · Release | Signed Android build and HTTPS web deployment | Device, accessibility and security checks pass for the release build |

Future Google exports and email delivery remain optional. No student needs an account or Google sign-in for the initial release.
