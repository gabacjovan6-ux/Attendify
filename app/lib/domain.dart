import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';
import 'package:intl/intl.dart';

import 'vault.dart';

typedef RowData = Map<String, dynamic>;
String uuid() => const Uuid().v4();
String now() => DateTime.now().toUtc().toIso8601String();
String digest(String value) => sha256.convert(utf8.encode(value)).toString();
DateTime manila(dynamic value) =>
    DateTime.parse(value.toString()).toUtc().add(const Duration(hours: 8));
String dateKey(DateTime day) => DateFormat('yyyy-MM-dd').format(day);
String today() => dateKey(manila(now()));
String stamp(dynamic value) => value == null
    ? 'Never'
    : DateFormat('MMM d, y · h:mm a').format(manila(value));
String clock(dynamic value) => DateFormat('h:mm a').format(manila(value));
RowData clone(RowData input) => jsonDecode(jsonEncode(input)) as RowData;
List<RowData> rows(dynamic list) => (list as List).cast<RowData>();
RowData findRow(List<RowData> list, String id) => list.firstWhere(
  (z) => z['id'] == id,
  orElse: () => throw 'Record unavailable. Refresh this class.',
);
List<String> roster(RowData s) => (s['roster'] as List).cast<String>();
const statuses = ['Present', 'Late', 'Absent', 'Excused'];
const studentFields = [
  'name',
  'number',
  'program',
  'year_level',
  'section',
  'email',
  'personal',
];
const subjectFields = [
  'code',
  'name',
  'instructor',
  'schedule',
  'academic_year',
  'semester',
];
const settingsFields = [
  'institution',
  'profile',
  'program',
  'year_level',
  'section',
  'academic_year',
  'semester',
];
const labels = {
  'name': 'Full name',
  'number': 'Student number',
  'program': 'Program',
  'year_level': 'Year level',
  'section': 'Section',
  'email': 'Institutional email',
  'personal': 'Personal email (optional)',
  'code': 'Subject code',
  'instructor': 'Instructor (optional)',
  'schedule': 'Class schedule',
  'academic_year': 'Academic year',
  'semester': 'Semester',
  'profile': 'Administrator name',
  'institution': 'Institution',
};
const sampleNames = [
  'Amara Flores',
  'Luis Dela Cruz',
  'Mika Santos',
  'Eli Navarro',
  'Clara Reyes',
  'Noel Ong',
  'Isa Ramos',
  'Leo Pascual',
  'Ivy Gomez',
  'Marco Lim',
  'Nina Rivera',
  'Ari Mercado',
  'Kian Mendoza',
  'Ava Sy',
  'Mara Aquino',
  'Nico Garcia',
  'Ria Castillo',
  'Ben Lopez',
  'Gio Santiago',
  'Maya Cruz',
  'Theo Valdez',
  'Lia Diaz',
  'Rafael Tan',
  'Sofia Velasco',
  'Kai Domingo',
  'Jana Lee',
  'Cleo Torres',
  'Sam Villanueva',
  'Leah Chua',
  'Jake Alba',
  'Aya Padilla',
  'Max Bautista',
  'Jo Vega',
  'Zia Garcia',
  'Paolo Medina',
  'Alix Silva',
];
const subjectNames = [
  'Database Management',
  'Computer Networking',
  'Web Development',
  'Object-Oriented Programming',
  'Data Structures and Algorithms',
];

class Tally {
  int present = 0,
      lateCount = 0,
      absent = 0,
      excused = 0,
      waiting = 0,
      completed = 0;
  int get attended => present + lateCount;
  int get total => attended + absent + excused + waiting;
  double? rate([bool include = false]) {
    final n = attended + absent + (include ? excused : 0);
    return n == 0 ? null : 100 * attended / n;
  }

  String percent([bool include = false]) =>
      rate(include) == null ? '—' : '${rate(include)!.toStringAsFixed(1)}%';
  List<dynamic> columns(bool include) => [
    present,
    lateCount,
    absent,
    excused,
    rate(include) == null
        ? null
        : double.parse(rate(include)!.toStringAsFixed(2)),
  ];
}

Tally tally(Iterable<RowData> meetings, {String? student, bool live = false}) {
  final total = Tally();
  for (final s in meetings) {
    if (s['status'] == 'Scheduled' ||
        (!live && s['status'] != 'Closed') ||
        (student != null && !roster(s).contains(student))) {
      continue;
    }
    if (s['status'] == 'Closed') total.completed++;
    for (final id in student == null ? roster(s) : [student]) {
      switch (s['marks'][id]?['status']) {
        case 'Present':
          total.present++;
          break;
        case 'Late':
          total.lateCount++;
          break;
        case 'Absent':
          total.absent++;
          break;
        case 'Excused':
          total.excused++;
          break;
        default:
          total.waiting++;
      }
    }
  }
  return total;
}

void validateStudent(RowData st, Iterable<RowData> people) {
  for (final f in studentFields.where((f) => f != 'personal')) {
    if ((st[f] ?? '').toString().trim().isEmpty) {
      throw '${labels[f]} is required.';
    }
  }
  if (st['name'].length > 150 || st['number'].length > 60) {
    throw 'Name or number is too long.';
  }
  for (final f in ['email', 'personal']) {
    if ((st[f] ?? '').toString().length > 254) {
      throw 'Email must be 254 characters or fewer.';
    }
    if ((st[f] ?? '') != '' &&
        !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(st[f])) {
      throw 'Check ${labels[f]}.';
    }
  }
  if (people.any(
    (x) =>
        x['id'] != st['id'] &&
        x['number'].toString().trim().toUpperCase() ==
            st['number'].toString().trim().toUpperCase(),
  )) {
    throw 'Student number already registered.';
  }
}

void issueSample(RowData s, {int? fixture}) {
  // Only built-in fictional students share sample cards across installations.
  // Real credentials come exclusively from the protected database procedure.
  final code = fixture == null
      ? 'AT1.${sha256.convert(randomBytes(32))}'
      : 'AT1.${digest("attendify.example.v1.$fixture")}';
  s['sampleProof'] = code;
  s['digest'] = digest(code);
  s['expires'] = DateTime.now()
      .toUtc()
      .add(const Duration(days: 365))
      .toIso8601String();
}

// A cutoff is inclusive. A missing cutoff keeps earlier releases compatible.
String scanStatus(RowData meeting, String at) {
  final captured = DateTime.parse(at);
  if (meeting['timed'] == true &&
      !captured.isBefore(DateTime.parse(meeting['end_at']))) {
    throw 'Attendance has ended. Use a manual correction with a reason.';
  }
  final lateAt = meeting['late_at'];
  return lateAt != null && !captured.isBefore(DateTime.parse(lateAt))
      ? 'Late'
      : 'Present';
}

DateTime manilaInstant(DateTime wall) => DateTime.utc(
  wall.year,
  wall.month,
  wall.day,
  wall.hour,
  wall.minute,
).subtract(const Duration(hours: 8));

RowData meetingData(
  RowData subject,
  DateTime start,
  DateTime end,
  bool open, {
  bool timed = false,
  int? lateMinutes,
  bool emailAbsent = false,
}) {
  if (lateMinutes != null &&
      (lateMinutes < 0 || lateMinutes >= end.difference(start).inMinutes)) {
    throw 'Choose a late cutoff from the start until before the end.';
  }
  if (!end.isAfter(start)) throw 'End time must be after the start.';
  if (open && roster(subject).isEmpty) {
    throw 'Enroll students before starting a meeting.';
  }
  return {
    'id': uuid(),
    'day': dateKey(start),
    'timed': timed,
    'email_absent': timed && emailAbsent,
    if (lateMinutes != null)
      'late_at': manilaInstant(start)
          .add(Duration(minutes: lateMinutes))
          .toIso8601String(),
    'subject_id': subject['id'],
    'start_at': manilaInstant(start).toIso8601String(),
    'end_at': manilaInstant(end).toIso8601String(),
    'status': open ? 'Open' : 'Scheduled',
    'roster': open ? [...roster(subject)] : <String>[],
    'marks': <String, dynamic>{},
    'generation': 1,
  };
}

RowData sampleClass() {
  final settings = <String, dynamic>{
    'profile': 'Alex Garcia',
    'institution': 'attendify.iq',
    'program': 'BSIT',
    'year_level': '2',
    'section': 'A',
    'academic_year': '2026–27',
    'semester': 'First semester',
    'logo': '',
  };
  final people = <RowData>[];
  for (final (i, name) in sampleNames.indexed) {
    final st = <String, dynamic>{
      'id': uuid(),
      'name': name,
      'number': '26-${1001 + i}',
      'email': 'student${i + 1}@example.test',
      'personal': '',
      'program': 'BSIT',
      'year_level': '2',
      'section': 'A',
      'created_at': now(),
      'archived': false,
    };
    issueSample(st, fixture: i);
    people.add(st);
  }
  final subjects = <RowData>[];
  for (final (i, name) in subjectNames.indexed) {
    subjects.add({
      'id': uuid(),
      'name': name,
      'code': 'IT ${[203, 206, 205, 202, 204][i]}',
      'instructor': '',
      'schedule': ['10:00 AM', '8:00 AM', '1:00 PM', '3:00 PM', '9:00 AM'][i],
      'academic_year': settings['academic_year'],
      'semester': settings['semester'],
      'archived': false,
      'roster': people
          .take([35, 36, 34, 35, 36][i])
          .map((p) => p['id'])
          .toList(),
    });
  }
  final meetings = <RowData>[];
  for (var i = 0; i < 12; i++) {
    final sub = subjects[[0, 1, 3, 2, 4, 0, 3, 2, 4, 1, 0, 2][i]];
    final date = manila(now()).subtract(Duration(days: i < 9 ? 10 - i : 0));
    final start = DateTime(
      date.year,
      date.month,
      date.day,
      i == 9
          ? 8
          : i == 11
          ? 13
          : 10,
    );
    final s = meetingData(
      sub,
      start,
      start.add(const Duration(minutes: 90)),
      i != 11,
    );
    if (i < 10) s['status'] = 'Closed';
    final ids = roster(s);
    for (var j = 0; j < (i == 10 ? 24 : ids.length); j++) {
      final abs = [4, 7, 3, 5, 2, 6, 4, 3, 5, 2, 0][i];
      final pos = (j + i * 5) % ids.length;
      final status = i == 10
          ? 'Present'
          : pos < abs
          ? 'Absent'
          : pos == abs
          ? 'Excused'
          : 'Present';
      final captured = DateTime.parse(s['start_at'])
          .add(Duration(seconds: j * 29))
          .toIso8601String();
      s['marks'][ids[j]] = {
        'status': status,
        'source': status == 'Absent'
            ? 'closure'
            : status == 'Present'
            ? 'scan'
            : 'manual',
        'recorded_at': captured,
        'original_time': status == 'Present' ? captured : null,
        'version': 1,
      };
    }
    meetings.insert(0, s);
  }
  return {
    'settings': settings,
    'students': people,
    'subjects': subjects,
    'sessions': meetings,
    'audit': <RowData>[],
  };
}

bool hasActiveCard(RowData student) {
  final expires = student['expires'];
  return student['archived'] != true &&
      student['digest'] != null &&
      expires is String &&
      DateTime.tryParse(expires)?.isAfter(DateTime.now()) == true;
}

String identify(RowData school, RowData meeting, String proof) {
  if (meeting['status'] != 'Open') throw 'Open the meeting before scanning.';
  if (!RegExp(r'^AT1\.[a-f0-9]{64}$').hasMatch(proof)) {
    throw 'Invalid QR code. Use an Attendify card.';
  }
  final hash = digest(proof);
  final student = rows(school['students'])
      .where((p) => p['digest'] == hash)
      .firstOrNull;
  if (student == null) {
    throw 'Card unknown or revoked. Check the last synchronization.';
  }
  if (!hasActiveCard(student)) {
    throw 'Archived student or expired card.';
  }
  final id = student['id'] as String;
  if (!roster(meeting).contains(id)) {
    throw 'Student is not enrolled in this session.';
  }
  final m = meeting['marks'][id];
  if (m != null) {
    if (m['status'] == 'Present' || m['status'] == 'Late') {
      throw 'Already recorded as ${m['status'].toString().toUpperCase()}. Original time ${clock(m["original_time"] ?? m["recorded_at"])}.';
    }
    throw 'Already marked ${m["status"]}. Use a manual correction.';
  }
  return id;
}

// The same projection drives the demo and the provisional Android record.
// The server rechecks every cloud command independently.
void project(RowData db, RowData event) {
  final d = clone(event['data']);
  final id = d['id'];
  final k = event['kind'];
  final at = event['at'];
  final people = rows(db['students']),
      subjects = rows(db['subjects']),
      meetings = rows(db['sessions']);
  final audit = <String, dynamic>{
    'action': k,
    'occurred_at': at,
    'entity_id': id,
    'reason': d['reason'] ?? '',
    'actor': db['settings']['profile'],
    'details': <String, dynamic>{},
  };
  if (k == 'student' || k == 'import') {
    for (final p in k == 'import' ? rows(d['rows']) : [d]) {
      validateStudent(p, people);
      if (p['edit'] == true) {
        findRow(people, p['id']).addAll(p);
      } else {
        p['archived'] = false;
        p['created_at'] = at;
        issueSample(p);
        people.add(p);
      }
    }
  } else if (k == 'archiveStudent') {
    findRow(people, id)['archived'] = d['archived'];
  } else if (k == 'rotate' || k == 'revoke') {
    final p = findRow(people, id);
    if (k == 'rotate') {
      issueSample(p);
    } else {
      p.remove('sampleProof');
      p['digest'] = null;
    }
  } else if (k == 'subject') {
    if (subjects.any(
      (s) =>
          s['id'] != id &&
          s['code'].toString().toUpperCase() ==
              d['code'].toString().toUpperCase() &&
          s['academic_year'] == d['academic_year'] &&
          s['semester'] == d['semester'],
    )) {
      throw 'Subject code already exists for this term.';
    }
    if (d['edit'] == true) {
      findRow(subjects, id).addAll(d);
    } else {
      subjects.add({...d, 'archived': false, 'roster': <String>[]});
    }
  } else if (k == 'archiveSubject') {
    if (meetings.any((s) => s['subject_id'] == id && s['status'] != 'Closed')) {
      throw 'Close all pending meetings first.';
    }
    findRow(subjects, id)['archived'] = d['archived'];
  } else if (k == 'enroll') {
    findRow(subjects, id)['roster'] = d['roster'];
  } else if (k == 'settings') {
    db['settings'] = d;
  } else if (k == 'session') {
    if (meetings.any(
      (s) =>
          s['subject_id'] == d['subject_id'] &&
          DateTime.parse(s['start_at'])
              .isAtSameMomentAs(DateTime.parse(d['start_at'])),
    )) {
      throw 'This meeting already exists.';
    }
    meetings.insert(0, d);
  } else if (['open', 'scan', 'manual', 'close', 'reopen'].contains(k)) {
    final s = findRow(meetings, id);
    final marks = s['marks'] as Map;
    if (s['generation'] != d['generation']) {
      throw 'Session changed. Refresh and try again.';
    }
    if (k == 'open') {
      if (s['status'] != 'Scheduled' || roster(d).isEmpty) {
        throw 'Select a scheduled meeting with enrolled students.';
      }
      if (s['timed'] == true &&
          !DateTime.parse(at).isBefore(DateTime.parse(s['end_at']))) {
        throw 'This session has ended. Create a new session.';
      }
      s['status'] = 'Open';
      s['roster'] = d['roster'];
      s['opened_at'] = at;
    } else if (k == 'close') {
      if (s['status'] != 'Open') throw 'Meeting is not open.';
      for (final pid in roster(s)) {
        marks[pid] ??= {
          'status': 'Absent',
          'recorded_at': at,
          'source': 'closure',
          'version': 1,
        };
      }
      s['status'] = 'Closed';
      s['auto_closed'] = false;
      s['closed_at'] = at;
    } else if (k == 'reopen') {
      if (s['status'] != 'Closed' || (d['reason'] ?? '').trim().isEmpty) {
        throw 'Enter a reason for reopening.';
      }
      marks.removeWhere((_, m) => m['source'] == 'closure');
      s['status'] = 'Open';
      s['auto_closed'] = false;
      s['generation']++;
      s['closed_at'] = null;
    } else {
      final pid = d['student_id'];
      final old = marks[pid];
      if (!roster(s).contains(pid) || s['status'] == 'Scheduled') {
        throw 'Student outside this roster.';
      }
      if (k == 'scan' && identify(db, s, d['proof']) != pid) {
        throw 'QR code mismatch.';
      }
      if (k == 'manual' &&
          ((d['reason'] ?? '').trim().isEmpty ||
              !statuses.contains(d['status']) ||
              (d['status'] == 'Absent' && s['status'] != 'Closed') ||
              d['version'] != (old?['version'] ?? 0) ||
              d['session_status'] != s['status'])) {
        throw 'Check the reason, meeting and current decision.';
      }
      final status = k == 'scan' ? scanStatus(s, at) : d['status'];
      audit['details'] = {
        'prior': old?['status'],
        'status': status,
        'student_id': pid,
      };
      marks[pid] = {
        'status': status,
        'source': k,
        'original_time': k == 'scan' ? at : old?['original_time'],
        'recorded_at': at,
        'version': (old?['version'] ?? 0) + 1,
      };
    }
  }
  rows(db['audit']).insert(0, audit);
}
