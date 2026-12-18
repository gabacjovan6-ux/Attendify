import 'dart:async';
import 'dart:convert';

import 'package:attendify/domain.dart';
import 'package:attendify/exports.dart';
import 'package:attendify/main.dart';
import 'package:attendify/repository.dart';
import 'package:attendify/vault.dart';
import 'package:excel_community/excel_community.dart' as xl;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:archive/archive.dart';

import '../tool/card_checks.dart';

class Fake implements Remote {
  RowData db = sampleClass();
  final accepted = <String>{};
  bool fail = false;
  @override
  Future<RowData> snapshot(String device) async => clone(db);
  @override
  Future<RowData> send(RowData event) async {
    if (accepted.add(event['event'])) project(db, event);
    if (fail) throw 'Lost reply';
    return {'ok': true};
  }

  @override
  Future<RowData> cards(List<String> ids) async => {};
}

class DelayedPull extends Fake {
  Completer<RowData>? response;
  @override
  Future<RowData> snapshot(String device) {
    final pending = response;
    response = null;
    return pending?.future ?? super.snapshot(device);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('card class is one line even when fields contain extra whitespace', () {
    expect(
      cardClassLine({'program': 'BSCS', 'year_level': '2', 'section': 'A'}),
      'BSCS 2A',
    );
    expect(
      cardClassLine({
        'program': ' BS\n Computer Science ',
        'year_level': '2nd Year',
        'section': 'Section\r\nB',
      }),
      'BS COMPUTER SCIENCE 2B',
    );
    expect(
      cardClassLine({
        'program': 'bsit',
        'year_level': 'Year 3',
        'section': 'sec. c',
      }),
      'BSIT 3C',
    );
    expect(cardClassLine({'program': 'BSIT'}), 'BSIT');
  });
  testWidgets(
    'changes to class fields redraw only the single text row below the name',
    (tester) async {
      await tester.runAsync(() async {
        final p = rows(sampleClass()['students']).first;
        final proof = p['sampleProof'] as String;
        final withLine = checkCardImage(
          await cardImage(p, proof, false),
          proof,
          'current.png',
        );
        final blank = checkCardImage(
          await cardImage(
            {...p, 'program': '', 'year_level': '', 'section': ''},
            proof,
            false,
          ),
          proof,
          'blank.png',
        );
        int changed = 0;
        for (var y = 0; y < withLine.height; y++) {
          for (var x = 0; x < withLine.width; x++) {
            if (withLine.getPixel(x, y).r != blank.getPixel(x, y).r) {
              if (y < 692 || y > 732) {
                fail('Class overlaps another field at y=$y');
              }
              changed++;
            }
          }
        }
        expect(changed, greaterThan(6000));
        expect(withLine.getPixel(240, 712).b, 255);
        expect(withLine.getPixel(240, 712).r, 213);
      });
    },
  );
  test('Manila attendance changes day at 16:00 UTC and retains the local start date', () {
    expect(dateKey(manila('2026-12-31T15:59:59Z')), '2026-12-31');
    expect(dateKey(manila('2026-12-31T16:00:00Z')), '2027-01-01');
    expect(dateKey(manila('2026-12-31T08:00:00-08:00')), '2027-01-01');
    final session = meetingData(
      {
        'id': 'subject',
        'roster': ['student'],
      },
      DateTime(2027, 1, 1, 0, 5),
      DateTime(2027, 1, 1, 1, 35),
      true,
    );
    expect(session['day'], '2027-01-01');
    expect(session['start_at'], '2026-12-31T16:05:00.000Z');
    expect(clock(session['start_at']), '12:05 AM');
    expect(clock(session['end_at']), '1:35 AM');
  });
  late Book b;
  String? stored;
  Future<void> save(String owner, String data) async {
    stored = data;
  }

  Future<String?> read(String owner) async => stored;
  setUp(() async {
    stored = null;
    b = Book('demo', null, save: save, read: read);
    await b.start(polling: false);
  });
  tearDown(() => b.dispose());
  RowData live() => b.meetings.firstWhere((s) => s['status'] == 'Open');
  RowData command() => {'id': live()['id'], 'generation': live()['generation']};
  RowData scan(int i) => {
    ...command(),
    'student_id': b.people[i]['id'],
    'proof': b.people[i]['sampleProof'],
  };
  test('fixture, normalized duplicate prevention, archived history', () async {
    expect(b.people.length, 36);
    expect(b.subjects.length, 5);
    expect(tally(b.meetings).completed, 10);
    final p = b.people.first;
    await expectLater(
      b.act('student', {...p, 'id': uuid(), 'number': ' ${p["number"]} '}),
      throwsA(isA<String>()),
    );
    final before = tally(b.meetings, student: p['id']).total;
    await b.act('archiveStudent', {'id': p['id'], 'archived': true});
    expect(tally(b.meetings, student: p['id']).total, before);
    expect(b.activeRoster(b.subjects.first).length, 34);
    expect(roster(live()).length, 35);
  });
  test(
    'QR, frozen roster, duplicates, invalidation and recorded time',
    () async {
      final s = live(), data = scan(24);
      final otherScreen = sampleClass();
      expect(
        identify(b.db, s, otherScreen['students'][24]['sampleProof']),
        b.people[24]['id'],
      );
      expect(() => identify(b.db, s, 'fake'), throwsA(contains('Invalid')));
      expect(
        () => identify(b.db, s, b.people.last['sampleProof']),
        throwsA(contains('not enrolled')),
      );
      await b.act('scan', data);
      final original = live()['marks'][data['student_id']]['original_time'];
      await expectLater(
        b.act('scan', data),
        throwsA(contains('Already recorded as PRESENT.')),
      );
      expect(live()['marks'][data['student_id']]['original_time'], original);
      await b.act('rotate', {'id': data['student_id']});
      expect(
        () => identify(b.db, live(), data['proof']),
        throwsA(contains('revoked')),
      );
    },
  );
  test(
    'scheduled, open, close, excuse, correction, reopen, denominators',
    () async {
      final s = live(), id = s['id'];
      expect(tally([s]).total, 0);
      expect(tally([s], live: true).absent, 0);
      await b.act('scan', scan(24));
      final cmd = command();
      await b.act('manual', {
        ...cmd,
        'student_id': b.people[25]['id'],
        'reason': 'approved',
        'status': 'Excused',
        'version': 0,
        'session_status': 'Open',
      });
      await b.act('close', cmd);
      final t = tally([b.meeting(id)]);
      expect([t.present, t.absent, t.excused], [25, 9, 1]);
      expect(t.percent(), '73.5%');
      expect(t.percent(true), '71.4%');
      expect(tally([]).rate(), isNull);
      await b.act('manual', {
        ...cmd,
        'student_id': b.people[26]['id'],
        'reason': 'verified',
        'status': 'Present',
        'version': 1,
        'session_status': 'Closed',
      });
      await b.act('reopen', {...cmd, 'reason': 'correction'});
      expect(tally([live()], live: true).waiting, 8);
      expect(b.db['audit'][1]['details']['prior'], 'Absent');
      final scheduled = b.meetings.firstWhere(
        (s) => s['status'] == 'Scheduled',
      );
      final list = b.activeRoster(b.subject(scheduled['subject_id']));
      await b.act('open', {
        'id': scheduled['id'],
        'generation': 1,
        'roster': list,
      });
      expect(roster(b.meeting(scheduled['id'])), list);
    },
  );
  test('failed storage does not acknowledge a scan', () async {
    final broken = Book(
      'demo',
      null,
      read: read,
      save: (_, data) async {
        if (data != stored) throw 'No space';
      },
    );
    await broken.start(polling: false);
    await expectLater(broken.act('scan', scan(24)), throwsA('No space'));
    expect(tally([broken.meeting(live()['id'])], live: true).present, 24);
  });
  test(
    'queue survives lost reply and process restart without replaying mark',
    () async {
      final server = Fake();
      stored = null;
      b = Book('u.c', server, save: save, read: read);
      await b.start(polling: false);
      server.fail = true;
      final event = scan(24);
      await b.act('scan', event);
      while (b.working) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(b.queue.length, 1);
      expect(server.accepted.length, 1);
      final at = live()['marks'][event['student_id']]['original_time'];
      b.dispose();
      server.fail = false;
      b = Book('u.c', server, save: save, read: read);
      await b.start(polling: false);
      expect(b.queue, isEmpty);
      expect(server.accepted.length, 1);
      expect(live()['marks'][event['student_id']]['original_time'], at);
      expect(b.box['synced'], 1);
    },
  );
  test(
    'CSV preserves zeroes, rejects duplicates and protects spreadsheet text',
    () {
      final data = csvBytes([
        template,
        ['Demo', '0001', 'IT', '2', 'A', 'a@example.test', ''],
        ['Demo', '0001', 'IT', '2', 'A', 'b@example.test', ''],
      ]);
      final res = parseStudents(data, b.people);
      expect(res.people.single['number'], '0001');
      expect(res.errors.single, contains('already'));
      expect(
        utf8.decode(
          csvBytes([
            ['=1+1'],
          ]),
        ),
        contains("'=1+1"),
      );
    },
  );
  test('AES-GCM detects tampered snapshots', () async {
    final key = randomBytes(32);
    final body = await seal(b.backup(), key, 'demo');
    expect(await unseal(body, key, 'demo'), b.backup());
    await expectLater(unseal(body, key, 'other'), throwsA(anything));
  });
  test('five XLSX sheets, filters, readable PDF and bulk QR sheets', () async {
    final report = Report(
      b.meetings.where((s) => s['status'] == 'Closed').toList(),
      b.people,
      b.subjects,
      b.settings,
      reportKinds.first,
      'All dates',
      false,
    );
    final bytes = workbook(report);
    final book = xl.Excel.decodeBytes(bytes);
    expect(book.tables.keys, orderedEquals(report.sheets.keys));
    final parts = ZipDecoder().decodeBytes(bytes);
    expect(
      parts.files
          .where(
            (f) =>
                f.name.startsWith('xl/worksheets/sheet') &&
                utf8.decode(f.content).contains('autoFilter'),
          )
          .length,
      5,
    );
    final pdf = await reportPdf(report);
    expect(ascii.decode(pdf.take(4).toList()), '%PDF');
    final payloads = await b.cards(
      b.people.map<String>((x) => x['id']).toList(),
    );
    expect(payloads.values.toSet().length, 36);
    final cards = await cardsPdf(b.people, payloads);
    expect(ascii.decode(cards.take(4).toList()), '%PDF');
  });
  testWidgets('PNG and JPG preserve dimensions, QR pattern and white margins', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final p = b.people.first;
      for (final format in [true, false]) {
        final bytes = await cardImage(p, p['sampleProof'], format);
        checkCardImage(
          bytes,
          p['sampleProof'],
          format ? 'demo.jpg' : 'demo.png',
        );
      }
    });
  });
  test('a slow background refresh cannot undo a confirmed edit', () async {
    final server = DelayedPull();
    stored = null;
    b.dispose();
    b = Book('u.c', server, save: save, read: read);
    await b.start(polling: false);
    final old = clone(b.db);
    final pending = Completer<RowData>();
    server.response = pending;
    final pull = b.sync();
    await Future<void>.delayed(Duration.zero);
    await b.act('settings', {...b.settings, 'profile': 'Updated admin'});
    pending.complete(old);
    await pull;
    expect(b.settings['profile'], 'Updated admin');
  });
  testWidgets('dashboard and roster adapt at phone and desktop widths', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final width in [390, 1366, 320]) {
      tester.view.physicalSize = Size(width.toDouble(), 1000);
      await tester.pumpWidget(
        MaterialApp(
          home: Workspace(
            key: ValueKey(width),
            book: b,
            toggle: () {},
            logout: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Live session'), findsOneWidget);
      final error = tester.takeException();
      if (error != null) {
        fail('Dashboard at $width px · $error');
      }
      await tester.ensureVisible(find.text('View roster'));
      await tester.tap(find.text('View roster'));
      await tester.pumpAndSettle();
      expect(find.text('Roster · 35'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
  testWidgets('administration pages render on narrow and wide screens', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final width in [360, 1280]) {
      tester.view.physicalSize = Size(width.toDouble(), 1050);
      await tester.pumpWidget(
        MaterialApp(
          home: Workspace(
            key: ValueKey(width),
            book: b,
            toggle: () {},
            logout: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final label in names.skip(1)) {
        if (width < 900) {
          await tester.tap(find.byTooltip('All pages'));
          await tester.pumpAndSettle();
          final menu = find.widgetWithText(PopupMenuItem<int>, label);
          await tester.ensureVisible(menu);
          await tester.tap(menu);
        } else {
          final link = find.text(label).first;
          await tester.ensureVisible(link);
          await tester.tap(link);
        }
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$label at $width');
      }
    }
  });
}
