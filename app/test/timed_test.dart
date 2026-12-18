import 'package:attendify/domain.dart';
import 'package:attendify/exports.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Manila midnight, grace boundary and closing instant', () {
    final start = DateTime.utc(2026, 12, 18, 23, 50);
    final subject = {
      'id': 's',
      'roster': ['a'],
    };
    final end = start.add(const Duration(minutes: 30));
    final m = meetingData(
      subject,
      start,
      end,
      true,
      timed: true,
      lateMinutes: 15,
      emailAbsent: true,
    );
    expect(m['late_at'], '2026-12-18T16:05:00.000Z');
    expect(m['email_absent'], true);
    expect(scanStatus(m, '2026-12-18T16:04:59Z'), 'Present');
    expect(scanStatus(m, '2026-12-19T00:05:00+08:00'), 'Late');
    expect(() => scanStatus(m, m['end_at']), throwsA(contains('ended')));
    expect(
      () => meetingData(subject, start, end, true, lateMinutes: 30),
      throwsA(isA<String>()),
    );
    expect(
      scanStatus(meetingData(subject, start, end, true), m['end_at']),
      'Present',
    );
  });
  test(
    'provisional late scan, duplicate, frozen roster, closure, and reports',
    () {
      final db = sampleClass();
      final sub = rows(db['subjects']).first;
      final p = rows(db['students']).first;
      final start = DateTime.utc(2026, 12, 19, 8);
      final m = meetingData(
        sub,
        start,
        start.add(const Duration(hours: 1)),
        true,
        timed: true,
        lateMinutes: 15,
      );
      rows(db['sessions']).add(m);
      final event = {
        'at': m['late_at'],
        'kind': 'scan',
        'data': {
          'id': m['id'],
          'student_id': p['id'],
          'generation': 1,
          'proof': p['sampleProof'],
        },
      };
      project(db, event);
      expect(() => project(db, event), throwsA(contains('LATE')));
      project(db, {
        'at': m['end_at'],
        'kind': 'close',
        'data': {'id': m['id'], 'generation': 1},
      });
      final t = tally([m]);
      expect(t.lateCount, 1);
      expect(t.attended, 1);
      expect(t.present, 0);
      expect(t.absent, 34);
      expect(t.rate(), closeTo(100 / 35, 0.001));
      final r = Report(
        [m],
        rows(db['students']),
        [sub],
        db['settings'],
        'Complete class',
        'Today',
        false,
      );
      expect(r.individual[1][r.individual.first.indexOf('Late')], 1);
      expect(r.details[1][4], 'Late');
      expect(r.absence.any((row) => row.contains(p['number'])), false);
    },
  );
}
