# Data model and transaction rules

> Phase 1 model. The [SQL migrations](../supabase/migrations/) define the actual schema. The diagram describes the main data relationships. A separate private `issuer` table holds the server key for card issuance. See [setup and recovery](cloud.md).

[Open the full-size diagram](relationships.svg). In VS Code, right-click the SVG and choose **Open With → Image Preview** if it opens as source. This is a design specification for the Supabase migration phase.

![Entity relationships for the class registry and attendance system](relationships.svg)

A **primary key** identifies one row. A **foreign key** keeps a reference attached to a real parent row. A **unique constraint** prevents two rows from claiming the same identity. PostgreSQL enforces these rules even if two devices send requests at once.

## Shared conventions

Use UUIDs for application identifiers. Create offline event and meeting IDs once on the device. Use PostgreSQL `timestamptz` for absolute times, `date` for the meeting's local class date, and text for numbers that might begin with zero. Mutable rows have `created_at`, `updated_at` and an increasing `version`. Add `archived_at` for archiveable entities. Use explicit lifecycle times for membership and token changes. Append-only rows have creation or receipt times and no client update path.

Join across scopes with composite foreign keys backed by unique parent keys. A UUID that exists in another class must still fail validation. Use restricted deletion for historical references and partial unique indexes for active relationships. All exposed tables require RLS. Keep device proofs, credential material and function helpers in protected schemas.

## Identity and authorization

| Entity | Required data and invariants |
| --- | --- |
| `institutions` | UUID, name, IANA timezone, optional private logo path and registry settings. This is the boundary for student number uniqueness. |
| `profiles` | Primary key references Supabase `auth.users.id`. Display name, theme, preferences and disabled time. No role editable from a profile form. |
| `classes` | Institution, program, year level, section, academic year and semester. Unique active cohort per institution and term. A new term gets a new class. |
| `class_memberships` | Class, profile, role, grantor and revocation time. Unique active class/profile pair. Permit only active administrators in version one. Reserve a teacher role with no inherited permissions. |
| `devices` | Profile, registration date, authorization expiry, last synchronization, revocation. Every device request must also pass a current class membership check. |

## Registry and credentials

| Entity | Required data and invariants |
| --- | --- |
| `students` | Institution, full name, student number, normalized student number, institutional email, optional personal email, registration date and archive time. Enforce nonempty trimmed values and basic email validity on the server. Unique `(institution_id, normalized_number)` including archived rows. Normalize by trimming and case-folding without dropping leading zeros. |
| `class_students` | Institution, class, student, joined and left times. One active link per class/student. Both parents must belong to the same institution. Program, year and section come from the selected class. A class president archives or restores their own link. Institution-wide retirement is a separate privileged operation. |
| `subjects` | Class, normalized code, name, optional instructor, schedule and archive time. Unique code within a class. Term fields come from the immutable class term. Multiple scheduled periods can be stored as child rows when structured timetables are introduced. |
| `enrollments` | Class, subject, class-student link, student, enrolled and ended times. Unique current subject/student pair. Both links refer to the same class and student. Ending an enrollment preserves historical roster references. A return creates a new enrollment interval. |
| `qr_tokens` | Institution, student, unique 32-byte digest, issuer key version, issue time, expiry, revocation, issuer and replacement reference. At most one unrevoked row per student. End an expired row before replacing it. A single opaque card works across authorized subjects. A class admin may only issue for their authorized roster. Require institution authorization for rotation affecting other classes. |

A registration procedure checks the institutional unique key even if an administrator cannot read all students. Report a generic conflict and route cross-class matches to the registry operator without exposing personal details. Keep historical term fields stable. Restrict profile edits that would change a student shared with another class.

## Meetings and their history

| Entity | Required data and invariants |
| --- | --- |
| `attendance_sessions` | Subject, class, local session date, planned start/end, actual open/close instants, creator, state, generation and roster revision. Planned end follows start. States are Scheduled, Open and Closed. Identify a meeting by its UUID, never just the subject/date pair. Two meetings on a day are possible. |
| `session_roster` | Session, class, subject, enrollment and student. Unique `(session_id, student_id)`. Reference the session by `(session_id, subject_id, class_id)` and enrollment by `(enrollment_id, subject_id, class_id, student_id)`. Snapshot membership at opening. An enrollment change never edits this list. |
| `attendance_records` | Current projection with session, student, unique roster reference, status, source, original scan time if any, recorded/updated times, actor, revision and last event. A composite reference ensures roster, session and student agree. Unique `(session_id, student_id)`. Possible statuses are PRESENT, ABSENT or EXCUSED. A missing projection means unscanned while open. |
| `attendance_events` | Immutable per-student history. Roster, event ID, command ID, actor, old/new status, source, reason, captured time and server time. A closure can create many events. Unique `(command_id, roster_id)`. Reference roster, so an automatic absence can be withdrawn without losing history. |
| `audit_logs` | Immutable class-level history. Actor, class, target type and UUID, action, before/after summary, reason, request ID and server time. Minimize personal fields and redact all tokens and credentials. Log authorization, roster and token changes, close, reopen, corrections, backups and exports. |
| `synchronization_logs` | Durable command receipts keyed by the event UUID, including actor, device, class, canonical request fingerprint, server time, result code and canonical row version. A replay returns the same result only to the same authorized principal with matching content. No raw proof goes in a receipt. |

**Counts are derived.** The session view starts at the frozen roster and left joins current marks. Before opening, show projected enrollment separately. After closure every roster row must have a mark. Roll up per session before joining other one-to-many tables. This avoids an audit event multiplying the number of presences.

Add indexes for active memberships by profile/class, class links by student, normalized lookup keys, active enrollments by subject/student, session history by subject/date, records by student/session, active token digest, event history by roster/time, audit by class/server time and receipts by device/time. Index the columns used by RLS policies. Benchmark search before introducing a full-text index.

## Transaction contracts for the migration phase

The client may call a narrow authenticated function or a protected endpoint implementing each operation. For each mutating command, check the authenticated actor and class, claim its unique idempotency key and compare the request fingerprint, then lock the relevant rows in a consistent order. Commit the changes, history and successful receipt together. A failed transaction rolls back the entire effect. Preserve retryable failures locally.

| Operation | Required checks and effect |
| --- | --- |
| Register or import | Validate the approved rows and all duplicate keys. Insert students, class links and credential references atomically. Return row-specific validation errors before committing. |
| Assign or end enrollment | Validate active class links, subject and date interval. Version the roster source, retain ended rows. |
| Issue, reprint or replace | Require scoped access, check revocation and expiry, lock the student and log the outcome. Only the protected issuer can derive the printable payload. |
| Create or open | Validate dates, subject and authorization. On opening, lock the subject and verify the expected roster revision, then copy eligible enrollments. Reject a stale offline snapshot into review. |
| Record a scan | Validate proof and subject, verify open state and generation, lock the session and roster row, then insert a first mark or return the existing decision and original time. No upsert may overwrite a manual decision. |
| Correct or excuse | Require a nonblank reason, an expected revision and valid transition. Reject an ordinary absence on an open meeting. Preserve the original scan time and append an event with both values. |
| Close | Lock the same session row used by scans. Fill missing roster rows as automatic ABSENT, write their events, check totals and set Closed in one transaction. Repeated closure is idempotent. |
| Reopen | Require fresh authorization, a reason and the expected version. Withdraw only automatic absence projections, append reversal events, advance the generation and log the change. |
| Read reports | Check class scope, filter only completed sessions, include archived people in historical joins and return counts with the selected denominator. |

**Permissions** · Unauthenticated requests return no class data. Inactive members and reserved roles see no rows. Administrators read only their authorized class and the minimum shared contact fields. Only trusted provisioning can grant membership. Never grant the client permission to update its own role, write a receipt, alter a historical event or insert a mark directly. Test policies for SELECT, INSERT, UPDATE, DELETE and RPC execution, including forged cross-class keys.

## Android device store

Mirror authorized projections of students, subjects, enrollment intervals, meetings, frozen rosters, marks, verifier digests and expiry/revocation metadata. Partition by signed-in user and class. Enable SQLite foreign keys on every connection and duplicate the session/student uniqueness rule locally.

| Additional local table | Purpose |
| --- | --- |
| `cache_state` | Owner, class, authorized device, completeness, roster revision, verified server time and last successful exchange |
| `outbox` | Stable command ID, ordering and dependency IDs, encrypted body, captured time, expected version, attempts, next retry, lease expiry, state and redacted failure reason |
| `local_events` | Append-only evidence of scans, corrections, conflicts and local closure, including original times and canonical acknowledgment links |
| `sync_history` | Attempt ID, start/end, acknowledged IDs, pending and failed counts, and redacted diagnostics |
| `review_items` | Local proposal, remote revision, reason for conflict, resolution action and reviewer |

Use one local transaction for an event, its projected mark and its queued command. A failed upload never removes the mark. A new login cannot silently claim the previous account's data. Test crashes before commit, after commit and after the remote commit but before local acknowledgment. See the [reconnection rules](architecture.md#reconnecting-safely).
