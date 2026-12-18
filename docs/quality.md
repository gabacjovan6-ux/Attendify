# Quality plan and review results

> This page covers the Phase 1 prototype. See [validation](validation.md) for the Flutter, SQL and Android tests.

## What was checked in Phase 1

On Windows, headless Chrome returned **PASS for 72 assertions per run** at seven content widths of 320, 360, 390, 430, 584, 818 and 1350 CSS pixels. The four narrowest runs used browser frames. The dashboard was also inspected visually in a [390 × 844 phone frame](dashboard-phone.png), at 834 pixels and in a [1366-pixel desktop window](dashboard-desktop.png). The first browser pass exposed missing SVG masks from local files. The preview now inserts Lucide paths directly.

The fixture contains 36 fictional students, five subjects, ten closed meetings, one open and one scheduled. Tests cover registration and duplicates, frozen rosters, simulated scan outcomes, queue retries in memory, closing and reopening, correction history, both rate formulas, sample QR vector rendering, navigation, page-level overflow and selected dialogs. The checks do **not** exercise a camera, signed credentials, Flutter, persistent storage, RLS, production downloads or network synchronization.

To repeat the checks in a separate browser tab, run this in PowerShell. The green result includes the actual browser width. An orange result lists failed assertions. Reload the tab after resizing. A message saying the checks did not finish means a script could not run. Open the browser console with **F12** and inspect the first error.

```powershell
Set-Location -LiteralPath (Join-Path $env:USERPROFILE "OneDrive\Documents\VS CODE\ATTENDIFY")
Start-Process -FilePath '.\docs\preview\checks.html'
```

[Check source](preview/checks.js) · [Sample state and attendance rules](preview/model.js) · [Return to the walkthrough](../README.md)

## Production acceptance tests

**All production cases below are pending.** Keep this matrix as the definition of completion for the later phases. Use invented data only. Record the app revision, device or browser version, expected and actual results and a privacy-safe screenshot or log for each run.

| Case | Test | Required evidence |
| --- | --- | --- |
| 01 | Register and update a student | Required fields and both email formats validated. Personal email may be blank. UUID remains stable. |
| 02 | Submit a duplicate number by form, concurrent API requests and CSV | Normalized number unique across the institution, including archived rows. Preview shows bad rows before commit. |
| 03 | Generate, reprint, replace and revoke a card | Decode opaque payload, confirm no personal data, reject expired and revoked values on the server. |
| 04 | Save PNG and JPG | Reopen both on Android and browser, verify correct identity, margins and decoding from print. |
| 05 | Save one QR PDF | Correct card, readable instructions, actual file and scan from paper. |
| 06 | Generate the full roster | One distinct credential per student, appropriate page breaks, valid bulk archive and successful decoding of first and last cards. |
| 07 | Create, edit and archive subjects | Validate term, code, schedule and retained meeting history. |
| 08 | Enroll, remove and reenroll | Independent subjects, no duplicate active link, prior meeting roster unchanged. |
| 09 | Schedule, start and reopen | Stable UUID, frozen enrollment, authorized transitions and mandatory reopen reason. |
| 10 | Scan a valid enrolled card | One durable PRESENT, identity, subject, capture time, feedback and updated tally. |
| 11 | Scan malformed, unknown, revoked and expired cards | Distinct safe feedback, no mark, no proof in diagnostics. |
| 12 | Rapid repeat, concurrent phones and lost server acknowledgment | One canonical mark and original time, duplicate message, no repeated audit effect. |
| 13 | Scan a valid card for another subject or class | Enrollment check fails without exposing another class's student data. |
| 14 | In airplane mode scan, kill the app and restart | SQLite retains the mark, original timestamp and pending command. A second scan is detected. |
| 15 | Reconnect after offline open, scan and close | Commands replay in order. Cloud and device counts and times agree. |
| 16 | Interrupt upload, expire auth, force a server conflict and retry | Retain evidence through restart. No overwrites across accounts. One review decision and an auditable resolution. |
| 17 | Race a scan against closing | A transactional outcome or an explicit review task. Never two final statuses. |
| 18 | Close a roster of 35 with 25 present and one excused | Before close, nine waiting and zero absent. After close, nine absent. Closing again makes no change. |
| 19 | Correct an absence and reopen | Reject blank reason. Keep actor, before/after values and original time. Automatically inferred absences alone return to unscanned. |
| 20 | Check denominators | 25 of 34 displays 73.5% excluding excuses. 25 of 35 displays 71.4% including them. No eligible meetings gives a blank export value. |
| 21 | Compare a student's closed sessions with their detail view | Totals and absence dates agree across filters, including archival and an all-excused term. |
| 22 | Compare two subjects, monthly trend and semester | Date boundaries use class timezone. No cross-subject leakage or average of percentages. |
| 23 | Export XLSX | Open all five sheets in two readers. Verify filters, widths, dates, leading zeros and rates against the same snapshot. |
| 24 | Round-trip CSV | Preserve commas, quotes, newlines, accents and zeros. Verify formula-like text stays inert in a spreadsheet. |
| 25 | Generate a multipage PDF for each report scope | Check branding, metadata, chart labels, repeated headings, non-Latin names, page breaks and print margins. |
| 26 | Exercise authorization in an isolated test database | Anonymous, revoked, teacher, other-class and wrong-device calls denied. No direct mark writes, self-promotion, log mutation or secret exposure. |
| 27 | Archive a student, end enrollment and restore | Past roster, timestamps, audit and percentages unchanged. New meetings reflect current enrollment only. |
| 28 | Use a physical Android camera | Test first launch without data after setup, deny and regrant permission, low light, repeated frames, rotation, backgrounding and manual fallback. |
| 29 | Exercise responsive Flutter Web and mobile layouts | Check 320, 360, 390, 768, 1024 and 1440 px, Chrome, Edge and a mobile browser, keyboard navigation, 200% text, screen reader output, reduced motion and print. |

## Test layers and failure drills

- **Dart unit tests** cover command validation, roster freezing, transition rules, count formulas, date windows, reconciliation and export sanitization. Use a fixed clock and stable fixture identifiers. Port the examples from the preview as expectations.
- **Flutter widget tests** exercise all form errors, focus restoration, bottom navigation, camera denied and missing-cache states. Compare screenshots at supported widths and with enlarged text. Verify every status has a spoken label.
- **Integration tests** run against an isolated local SQLite database and a disposable Supabase test project with two classes, two administrators, a revoked account and an unprivileged profile. Use separate authenticated sessions to check RLS and race conditions. Reset fictional fixtures between cases.
- **Recovery drills** interrupt a transaction before commit, after local commit and after server commit. Run out of disk space, revoke a card while offline, roll back the device clock, lose the phone and restore an encrypted snapshot on a replacement. Try a damaged backup and a wrong recovery key. Both must leave the working copy unchanged.
- **Release gate** include an actual signed Android build and deployed HTTPS Flutter Web build, actual camera scans, downloaded files reopened, disaster recovery and access-control evidence. Record all limitations before a class administrator enters real student information.
