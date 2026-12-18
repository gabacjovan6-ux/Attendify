# How Attendify will record a meeting

> Phase 1 design archive. For the implementation and current offline behavior, see the [app guide](../README.md) and [cloud guide](cloud.md).

**Design decision** · Use one Flutter project for Android and the web. The shared Dart layer owns attendance rules. The Android device writes each scan to SQLite first. Supabase Auth identifies the administrator and PostgreSQL makes the final decision about each shared change.

## Components and boundaries

```text
 Android phone                                  Desktop or mobile browser
 camera → Flutter Material 3                    Flutter Web → admin forms
             │                                            │
             └──────── shared Dart use cases ─────────────┘
                        │                      │
              Android repository           web repository
                        │                      │
              local SQLite + outbox            │
                        │                      │
                  sync worker                  │
                        └──── authenticated HTTPS ────┐
                                                     │
         Supabase Auth → identity → Postgres functions and RLS
                                     │                 │
                            normalized tables     audit and receipts
                                     │
                           reporting queries
     Protected QR issuer → server secrets and token verifier records
```

**Repository** means the part of the app that loads and saves information. The same screen can ask for a roster through a repository on either platform. The Android repository reads a device copy. The web repository reads the shared database. **Outbox** means the local list of changes the phone still needs to upload. **RLS** is the database's row-level security check for each user and class.

The web dashboard starts online-only. Phone browsers get a responsive layout and a clear disconnected state. Android provides the required offline scanning. Avoid persistent student lists and refresh tokens on shared school browsers. Student cards work on paper or on screen, without a student account. A lightweight database change signal can prompt a refresh while connected. A full versioned pull after reconnect remains authoritative.

### Proposed Flutter layout

```text
attendify/
  lib/
    app/                 startup, navigation, responsive shell, dependency wiring
    design/              colors, typography, icons, components, chart primitives
    domain/              attendance rules, commands, reports, repository interfaces
    data/local/          Drift tables, encrypted fields, outbox and sync history
    data/remote/         authenticated API, error mapping and versioned downloads
    sync/                upload order, retry scheduler and conflict resolution
    features/
      access/            sign-in, lock, account switch and class selection
      dashboard/         today's summary, activity and shortcuts
      students/          registry, CSV review and student detail
      subjects/          subjects and enrollments
      cards/             issuance, replacement, print layout and downloads
      sessions/          live roster, camera, manual entries and closure
      insights/          filters, charts, reports and export adapters
      settings/          profile, class defaults, devices, backups and audit
  assets/                licensed fonts, Lucide SVGs and branding
  test/                  Dart rules, repositories and widget tests
  integration_test/      device and web journeys
supabase/
  migrations/            schema, functions, permissions and indexes
  functions/             QR issuance and protected export integrations
  tests/                 database permissions, concurrency and restoration
```

This tree describes future application code. Keep the design example out of production builds. Start with plain Dart models, immutable view state and Flutter's built-in state tools. Keep the UI independent of camera and database plugins so tests can supply fake adapters.

## A student presents a card

1. The administrator signs in online on a trusted device. The service checks active class membership. The phone downloads one consistent class snapshot with students, enrollment, active token digests, expiry dates, meetings and roster versions. Show the last successful refresh.
2. For a scheduled meeting, **Start** captures that subject's active enrollment IDs. A roster freezes at opening. Students who join later appear at the next meeting. An existing open session can be downloaded before class. To open one offline, require a complete cached roster, a valid device authorization and a stable meeting UUID. Store the roster version with the event.
3. The camera decodes only the allowed version and length. Compare a SHA-256 digest of the opaque payload against the cached verifier. Check expiry, revocation, archived status, subject, open meeting and roster membership. Never trust a student ID supplied by a card.
4. In **one SQLite transaction**, reserve the student/session pair, save the local mark with the original UTC capture time, append a history event and queue its outgoing command. Confirm success and vibrate only after commit. If the device runs out of space, show that nothing was saved and allow retry or a paper fallback.
5. A second scan shows **Already recorded as PRESENT.** with the first time. A prior excuse or manual decision opens the correction route. A camera debounce reduces repeated frames. A database uniqueness constraint handles real concurrency.
6. The user can close offline. The device computes a provisional result and queues the close after earlier scans for this meeting. The server independently locks the meeting and fills only missing roster entries. An open meeting has unscanned students, never inferred absences.
7. A correction needs a reason and an expected record revision. Keep the original time, prior status, reason, actor and server time. Reopening requires a fresh authorized action and a reason. Remove only automatically inferred absences from the current projection, keeping immutable events. Freeze the same roster, increment the meeting generation and exclude the open meeting from final analytics again.

### A worked example

With 35 enrolled, 25 present and one excused, **nine students are unscanned** until closure. After closure the meeting has 25 present, nine absent and one excused. The rate excluding excuses is 25 ÷ 34 = **73.5%**. Including them gives 25 ÷ 35 = **71.4%**. Correcting one absence to present changes the current report and leaves a record of the old decision.

## Reconnecting safely

An event has an immutable UUID, device ID, actor, class, meeting and student references where applicable, capture timestamp, operation, meeting generation, expected revision and dependencies. A separate server receipt records processing time and the outcome. Never accept the acting identity or role merely because it appears in a request.

| What happens | Phone behavior | Server behavior |
| --- | --- | --- |
| Signal returns, app resumes or user taps Sync | Check actual authenticated reachability, then send dependencies first, one ordered stream per meeting | Validate role, device, class and content inside the transaction |
| Same event is retried after a lost reply | Reuse the same UUID and payload | Return the committed receipt. Reject a changed payload reusing that ID |
| Two phones scan the same student | Keep local evidence until the canonical row arrives | Lock the session, keep the first accepted record and return its original time for the duplicate |
| Network failure or temporary server error | Keep the event and mark. Retry with capped exponential backoff and jitter | Commit both the effect and receipt, or neither |
| Token revoked, stale roster, ambiguous device time, outdated generation or session closed elsewhere | Flag **Needs review** with both versions. Keep local evidence and pause dependent closure | Reject automatic overwrites. An authorized reviewer accepts a reasoned correction or dismisses the proposal with an audit entry |
| Role removed, access token expired or user changed | Lock records to the original account and class. Reauthenticate before any retry | Recheck membership. A new account cannot upload another user's queue |
| Scan arrives after another device closed | Show a review task even if the phone captured it before closure | Keep the closed result until a human authorizes a correction. Never silently reopen |

Use a single worker lease per device and persist in-flight state. Recover expired leases on restart. Separate retryable failures from permanent conflicts to avoid an endless retry loop. Acknowledge locally in one transaction. Then pull authorized updates including archives and revocations, merge without overwriting pending edits and advance the cursor only after commit. Start with full per-class snapshots at this scale. If incremental sync is added, use a commit-ordered change feed with tombstones and a full refresh on cursor expiry. A wall-clock timestamp alone can miss changes.

Show pending as all unresolved events, failed as a subset of pending, successful as distinct acknowledged event IDs and last sync as the last completed exchange. Show offline marks as **Saved on device**. No connectivity icon guarantees that the cloud accepted a scan.

## Access, privacy and recovery

- **Authorization** · Administrators are provisioned by a trusted institutional operator. No public form grants admin. A profile alone gives no class access. Reserve teacher membership without initial permissions. Students present a card and have no API access. Protect administrator sign-in with MFA, lock after inactivity, and require fresh authentication for sensitive recovery and role changes.
- **Database** · Enable RLS on all exposed tables. Default deny anonymous access. Limit selection to active membership and the permitted class roster. Use narrow projections for contact details. Disallow direct client writes to marks, membership, logs and token tables. Authorize server functions independently, lock relevant rows, use an empty search path with schema-qualified names and grant execution only to intended roles. Never ship a service-role key. See [Supabase RLS](https://supabase.com/docs/guides/database/postgres/row-level-security) and [function permissions](https://supabase.com/docs/guides/database/functions).
- **Cards** · Generate a random token identifier server-side. A protected issuer derives a 256-bit opaque value with a server-only versioned HMAC key over a canonical encoding of a domain label, institution UUID and token UUID. Encode a format prefix plus the value. Retain the digest, version and validity metadata. Authorized reprints recompute the same value on the server. Rotation revokes the old row and inserts a fresh ID atomically. Retain needed key versions securely until reissuance. Never log payloads or embed names in the code.
- **Offline proof** · A verifier digest alone must never authorize a server scan. Keep a device-encrypted copy of the scanned proof only in the pending event until acknowledgment. Send it over authenticated TLS to the protected validator, which recomputes the digest and verifies registration, current revocation and the capture window. Redact requests, telemetry and error details. A compromised device or shared photograph can still impersonate a cardholder. Display the matched name and number for the president to check in person.
- **Offline limits** · A disconnected phone cannot learn about new revocations. Use a server-issued, time-bounded offline authorization and show the cache age. A proposed default is one school day after the last successful refresh, subject to institutional policy. When stale, keep evidence as provisional for review and offer manual recording. Flag clock rollback. Never silently discard unuploaded work.
- **Device** · Keep authentication secrets in OS-backed storage, with a separate protected key for local encryption. Use a tested encrypted SQLite configuration or authenticated encryption of private fields and event payloads. Drift itself does not encrypt the database. Minimize cached columns, exclude secrets and plaintext databases from automatic backups, separate accounts, and block destructive sign-out until pending events are safely handled. Use short browser sessions and clear local state on sign-out.
- **Backups** · Offer a consistent, versioned encrypted export of the Android store, including unsent event IDs, using an authenticated backup format and a separately safeguarded recovery key. Exclude login credentials. Verify integrity, schema, class and owner in a staging database, retain a rollback copy, merge by event UUID and reconcile against cloud receipts before switching over. Never restore old revocation state directly over current data.
- **Cloud and device loss** · Verify the project's [backup coverage](https://supabase.com/docs/guides/platform/backups). Schedule encrypted logical exports where needed, back up file objects and issuer keys separately, restrict access and rehearse restores in isolation. Revoke sessions and device authorization after loss. Sign in on a trusted replacement, pull the authoritative snapshot and restore any newer encrypted queue. Unsynced records on a lost phone without a backup cannot be recovered from Supabase.
- **Data handling** · Keep real rosters, backups, downloaded cards, keys and exports outside this OneDrive source folder. Use institution-approved locations and retention rules. Restrict exports and audit who generated them. Collect only the fields needed for attendance. Prefer private storage for an uploaded institution logo. Generate report and card files on demand.

## Shared calculations and future delivery

Filter by authorized class, subject, student, academic year, semester and local date bounds before aggregating. Store UTC instants and the meeting's local class date with its timezone. Default to Asia/Manila for this design. Convert inclusive dates to a half-open interval ending at the next local midnight. Only closed meetings count. Use that meeting's captured roster and current marks, including archived students. Aggregate counts before division. A zero denominator displays a dash and exports a blank numeric cell. Keep full precision until formatting.

A single immutable report model supplies UI tables, charts, XLSX, CSV and PDF. Include filters, denominator policy, revision time and any provisional state. Keep final cloud reports separate from a locally pending preview. CSV imports use a header template and a validation preview. Reject conflicting student numbers both in the file and registry, report row numbers and save the approved set atomically. Encode spreadsheet text as text and neutralize formula-like CSV cells.

Future Google Sheets, Drive and email adapters can consume the same prepared files through explicit administrator actions, narrowly scoped OAuth and protected server-side credentials. They have no role in recording attendance or normal sign-in.
