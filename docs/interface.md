# Attendify interface guide

> Phase 1 design archive. See the [current app and screenshots](../README.md) for the implemented interface.

Start with the [desktop design](preview/index.html) or the [390-pixel phone design](preview/phone.html). Their shared example data resets on refresh. This guide describes the full intended experience, including screens and controls still to be implemented.

## Navigation

On a desktop, let the class president see today's schedule, the open meeting and recent attendance without switching pages. Put the current class in the top bar and keep the primary scanner action inside the live meeting. Place connection state, notifications and the administrator profile above the workspace.

| Available width | Navigation | Content layout |
| --- | --- | --- |
| 1091 px and wider | Labeled sidebar with Dashboard, Students, Subjects, Attendance sessions, QR generator, Analytics, Reports and Settings | Four summary tiles and two columns. The live meeting receives the wider column. |
| 821–1090 px | Compact icon rail with tooltips, keyboard focus and accessible names | Two columns where space allows. Let long subject names wrap. |
| 820 px and narrower | Home, Students, Scan, Subjects and Reports below the content. Avatar opens Settings. The top menu also gives access to sessions, QR, analytics and history. | Stack meeting, schedule, chart and activity. At 660 px or below, use a two-by-two summary and full-width forms. |

This layout keeps five equally spaced phone targets. The administrator avatar is a direct sixth destination for Settings. Use available width from Flutter `LayoutBuilder`, not the device model. Keep the scanner reachable with one hand, respect safe areas and leave the final row above bottom navigation. Let only wide tables scroll horizontally. On a phone, prefer a named student row with status and a detail sheet for changes.

## Screen map and decisions

| Destination | Primary interaction | Important feedback and alternate paths |
| --- | --- | --- |
| Sign-in and class selection | Authenticate an invited administrator, select an authorized class, download roster | Show last verified class, unsynced subjects and cache age. First use offline explains how to prepare the device. Lock on user change. |
| Dashboard | Open the live meeting or create one | Show active students, subjects, today's meeting count, present/absent marks across today's meetings and pending sync. Show recent activity, closed-meeting trend, subject overview and direct actions. If several meetings are live, require explicit selection. |
| Students | Search by name or number, filter by program/year/section, add or select a student | Profile shows registration date, institutional and optional personal email, status, QR reference, enrollments and history. Edit, archive, restore, export and view a replacement card from the profile. |
| Import | Download template, choose CSV, review columns and preview rows | Show row number, proposed values and specific problems. Reject missing names, invalid emails, duplicates in this file and registry conflicts. Show approved count before an atomic save. Preserve the file for correction on failure. |
| Subjects | Create or edit code, name, schedule, term and optional instructor | Detail contains enrolled students and subject-only history. Add or end enrollments with a confirmation count. Archiving explains what will remain in reports. |
| Attendance sessions | Choose subject, local date and start/end, then schedule or start | Scheduled shows expected students. Open freezes the roster. A close confirmation states the exact number about to become absent. Closed shows final totals and a reasoned reopen action. |
| QR generator | Select one or many active students, inspect a card, download | Show branding, printed name, number, program, year and section, scanning instruction and high-contrast QR with quiet zone. Support PNG, JPG, single PDF, print sheets and bulk files. Replacement invalidates the old card and warns about disconnected devices. |
| Scanner and roster | Scan, check the matched identity, switch to manual entry | Keep subject, date, present count, unscanned count, last result and connection status visible. Show full roster, recent scans, unscanned filter, correction reason and audit link. |
| Analytics | Choose scope and denominator | Show enrolled, completed, present, absent, excused and rate. Include student breakdown, meeting history, absence dates by subject and a text/table alternative for each chart. |
| Reports | Select report, filters and output, inspect preview, save locally | Seven report scopes, export progress, safe cancellation, save location and retry. Disable final export when a required sync conflict is unresolved. Never send automatic email. |
| Settings | Edit institution, logo, term defaults, section, administrator and theme | Include device sync, encrypted local backup and restore, audit log, data export, security, privacy and sign-out. If queued changes exist, show the exact count and recovery options. |

**CSV template header** · Use UTF-8, preserve leading zeros in student numbers and treat an empty personal email as absent. Assign UUID, registration date and token on the server.

```csv
full_name,student_number,program,year_level,section,institutional_email,personal_email
Robin Chan,002701,BSIT,2,A,robin.chan@example.edu,
```

## Scanner state design

```text
Choose subject → select or start meeting → verify local roster → ask for camera
      → ready → detect one QR → validate → commit locally → confirmation → ready
                    │               │            │
                    └─ invalid      └─ conflict  └─ storage error
                         ↓                 ↓             ↓
                    try again       review roster    retry or paper log
```

| State | Show on the screen | Behavior |
| --- | --- | --- |
| Ready | Subject, date, live tally, camera frame and **Manual entry** | Start only while foregrounded. Pause during dialogs and when the app is backgrounded. |
| First permission request | “Use the camera to read student QR cards.” | Ask in context. Denied permission offers retry, device Settings and manual entry. Never trap the user in a prompt loop. |
| Camera unavailable | “Camera unavailable. Close other camera apps or use manual entry.” | Release camera resources. Keep session and roster intact. |
| Accepted locally | Name, number, subject, PRESENT, local date/time and saved/sync state | One short haptic response after durable commit. Announce the result to assistive technology without moving focus off the scanner. |
| Duplicate | **Already recorded as PRESENT.** and the original local time | Do not append a new mark. Let the same card leave the frame before reading it again. |
| Bad, revoked or expired code | “This card is invalid or no longer active.” | No write. Offer rescan or authorized lookup. Never show a raw token. |
| Unknown locally | “Student not found on this device. Check the last sync.” | Distinguish an incomplete cache from a known nonmember. Offer refresh or a provisional note for review. |
| Not enrolled | “This student is not on this meeting’s roster.” | Show the selected subject. Offer switch or review, without auto-enrolling the student. |
| Existing decision | “Marked Excused. A reason is required to change it.” | Show current value, correction choices, original timestamp and mandatory reason. |
| Missing cache | “Download this subject before scanning offline.” | Return to cached subjects. Permit a clearly separate contingency record without inventing an enrollment. |
| Saving failed | “Attendance was not saved. Free device space and retry.” | Keep the last identity visible for manual fallback. Do not give success feedback. |
| Cloud disagreement | Both local and server decisions with times | Administrator reviews, enters a reason and resolves. Keep evidence until acknowledged. |

Never infer absence from an empty scan list while a meeting is open. A closure dialog reads “9 unscanned students will be marked absent. 25 present and 1 excused will stay unchanged.” The preview uses a sample selector in place of the camera and simulates connection changes.

## Shared design tokens

The example centralizes CSS tokens in [design.css](preview/design.css). Port these to a Material 3 theme and reusable Dart widgets. Soft Blue leads the brand. Use Deep Slate Blue for readable actions and selected navigation. Reserve saturated colors for small state indicators, with text alongside.

| Token group | Exact starting values | Use |
| --- | --- | --- |
| Brand | Powder `#DCEBFA` · Soft `#A9C9E8` · Muted `#6F9FCB` · Deep `#365777` | Selection, illustration, progress and actions |
| Secondary | Lavender `#F0EAF8` · Mint `#DDF1E7` · Peach `#F9E8D5` · Butter `#FFF2CC` | Secondary information, success, attention and notices |
| Surfaces | Cloud `#F8FAFC` · White `#FFFFFF` · Border `#E5EAF0` | Page, panels and dividers |
| Text | Dark Slate `#263445` · Secondary Slate `#64748B` | Headings, readable copy and supporting details |
| States | Success `#16A34A` · Warning `#D97706` · Error `#DC2626` · Information `#6F9FCB` | Pair with text and shape. Red is reserved for errors and critical warnings. |

- **AppColors and AppTypography** · Bundle Inter locally, with language-appropriate fallbacks. Start with 30/36 px desktop and 24/30 px phone titles, 18/24 px section titles, 16/24 px body, 14/20 px controls and 12–13 px secondary information. Use medium or semibold labels and tabular figures. Respect user scaling.
- **AppIcons** · Use Lucide SVGs, 20–24 px, round joins and caps, two-unit stroke. Custom check-in mark and book illustration remain SVG. Decorative graphics are hidden from screen readers. Icon-only controls require accessible labels.
- **AppButtons, AppCards and AppInputs** · Use a four-pixel spacing grid, 16–24 px panel padding, 12–18 px card corners, 10–12 px field corners, light outlines and restrained shadows. Give critical phone controls a minimum 48 logical pixel hit area. Place field-specific errors underneath with preserved input.
- **AppTables and AppBadges** · Left-align names, align numeric values by column and retain headers during review. Pair status color with a visible label. Show unscanned, offline, pending, failed and excused as distinct conditions.
- **AppNavigation and AppDialogs** · Restore focus on dismissal, support Escape and keyboard traversal, preserve filters and scroll position between details and lists, and confirm destructive actions with the exact effect. Use restrained transitions and honor reduced motion.
- **AppCharts** · Show directly labeled values, a meaningful baseline, denominator policy, reporting dates and an accessible table. Use categorical bars for student/subject comparisons, stacked totals for status distribution and monthly activity, and dated lines for trends. Do not draw missing observations as zero.

| Action | Lucide asset | Action | Lucide asset |
| --- | --- | --- | --- |
| Dashboard | layout-dashboard | Students | users |
| Add student | user-plus | QR generator | qr-code |
| Scanner | scan-line | Subjects | book-open |
| Attendance | clipboard-check | Present | circle-check |
| Absent | circle-x | Excused | calendar-check |
| Analytics | chart-no-axes-combined | Reports | file-spreadsheet |
| PDF | file-down | Sync | cloud-upload |
| Offline | wifi-off | Settings | settings |
| Search | search | Notifications | bell |
| Profile | circle-user | Sign out | log-out |

## Report layout contract

The subject, student, whole-class, monthly, semester, absence-monitoring and individual-session reports read from the same filtered snapshot. Scope controls include subject, student, year, semester, month and custom date range. Show whether excuses are included. Use closed meetings only. A student with no eligible meetings displays a dash.

**PDF** · Top block includes Attendify branding, configured institution and logo, program, year level, section, academic year, semester, subject, optional instructor, reporting period and generation date. Follow with enrolled headcount, status totals, rate and a labeled chart. Repeat table headings and page numbers. Wrap long names, use landscape for wide tables, embed fonts and verify print margins.

**XLSX** · Order the sheets as Attendance Summary, Student Attendance Records, Absence Monitoring, Attendance History and Subject Statistics. Freeze header rows, set readable widths, enable filters, preserve student numbers as text, use typed dates and write calculated numeric percentages.

**CSV** · Export the selected table as UTF-8 with standard quoting, explicit dates, consistent scope and protected text cells. Confirm the chosen destination before replacing an existing file.

## Examples that still require production work

The prototype concentrates on the dashboard-to-scan journey. The scanner is simulated, the date and semester are fixed, the report preview covers four table layouts, and the QR contains a synthetic example reference. Account flows, real imports, administration beyond the sample forms, full filter combinations, download formats, secure storage, conflict resolution and device permissions remain implementation work. The [quality plan](quality.md) separates design checks from those tests.
