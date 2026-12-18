// Invoked only by tools/test-db.ps1 -WithClient, against a disposable server.
// The adapter replaces Auth/HTTP, while the repository, event payloads,
// authorization role, PostgreSQL functions and returned snapshots are real.
import 'dart:convert';
import 'dart:io';

import 'package:attendify/domain.dart';
import 'package:attendify/repository.dart';
import 'package:flutter_test/flutter_test.dart';

Future<String> sql(String input) async {
  final env = Platform.environment;
  if (env['PGHOST'] != '127.0.0.1' || env['ATTENDIFY_FIXTURE_PSQL'] == null) {
    throw StateError('Run tools/test-db.ps1 -WithClient on a test machine.');
  }
  final proc = await Process.start(env['ATTENDIFY_FIXTURE_PSQL']!, [
    '-X',
    '-qAt',
    '-v',
    'ON_ERROR_STOP=1',
    '-f',
    '-',
  ]);
  final result = utf8.decoder.bind(proc.stdout).join();
  final error = utf8.decoder.bind(proc.stderr).join();
  proc.stdin.add(utf8.encode(input));
  await proc.stdin.close();
  if (await proc.exitCode != 0) throw StateError(await error);
  return (await result).trim();
}

class LocalPostgres implements Remote {
  LocalPostgres(this.user, this.group);
  final String user;
  final String group;
  bool reachable = true;

  Future<RowData> call(String expression) async {
    if (!reachable) throw const SocketException('Test disconnected');
    final output = await sql("""
      set role authenticated;
      set "request.jwt.claim.sub" = '$user';
      select $expression;
    """);
    return jsonDecode(output) as RowData;
  }

  @override
  Future<RowData> cards(List<String> ids) => call(
    "public.attendify_cards('$group', array['${ids.join("','")}']::uuid[])",
  );

  @override
  Future<RowData> snapshot(String device) =>
      call("public.attendify_snapshot('$group', '$device')");

  @override
  Future<RowData> send(RowData event) {
    final bytes = base64Encode(utf8.encode(jsonEncode(event)));
    return call(
      "public.attendify_apply('$group', convert_from(decode('$bytes','base64'),'UTF8')::jsonb)",
    );
  }
}

Future<void> settled(Book book) async {
  for (var i = 0; i < 500 && book.working; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  expect(book.working, isFalse);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('two client stores reconcile offline scans through PostgreSQL', () async {
    final uid = uuid();
    final group = await sql("""
      insert into auth.users(id) values('$uid');
      select attendify.provision('$uid','Test Admin','Fictional College','IT','2','A','2026-27','1');
    """);
    final store = <String, String>{};
    final connection = LocalPostgres(uid, group);
    Book client(String name, Remote remote) => Book(
      name,
      remote,
      read: (owner) async => store[owner],
      save: (owner, data) async {
        store[owner] = data;
      },
    );
    final desk = client('desk', LocalPostgres(uid, group));
    addTearDown(desk.dispose);
    await desk.start(polling: false);
    expect(desk.demo, isFalse);
    expect(desk.people, isEmpty);
    expect(desk.subjects, isEmpty);
    expect(desk.meetings, isEmpty);
    final first = uuid(), second = uuid(), subject = uuid();
    await desk.act('import', {
      'rows': [
        for (final id in [first, second])
          {
            'id': id,
            'name': id == first ? "Test O'Neil" : 'Test Lee',
            'number': id == first ? 'T-01' : 'T-02',
            'email': '$id@example.test',
            'program': 'IT',
            'year_level': '2',
            'section': 'A',
          },
      ],
    });
    await desk.act('subject', {
      'id': subject,
      'name': 'Databases',
      'code': 'DB1',
      'schedule': 'Monday',
      'academic_year': '2026-27',
      'semester': '1',
    });
    await desk.act('enroll', {
      'id': subject,
      'roster': [first, second],
    });
    final codes = await desk.cards([first, second]);
    final phone = client('phone', connection);
    await phone.start(polling: false);
    expect(phone.device, isNot(desk.device));
    final start = manila(now());
    final meeting = meetingData(
      phone.subject(subject),
      start,
      start.add(const Duration(hours: 1)),
      true,
    );
    final id = meeting['id'] as String;
    connection.reachable = false;
    await phone.act('session', meeting);
    await settled(phone);
    expect(identify(phone.db, phone.meeting(id), codes[first]), first);
    await phone.act('scan', {
      'id': id,
      'generation': 1,
      'student_id': first,
      'proof': codes[first],
    });
    await settled(phone);
    await phone.act('close', {'id': id, 'generation': 1});
    await settled(phone);
    expect(phone.queue.length, 3);
    final queuedScan = clone(phone.queue[1]);
    phone.dispose();
    expect(desk.meetings, isEmpty);

    final rebooted = client('phone', connection);
    addTearDown(rebooted.dispose);
    await rebooted.start(polling: false);
    expect(rebooted.queue.length, 3);
    connection.reachable = true;
    await rebooted.sync();
    expect(rebooted.queue, isEmpty, reason: rebooted.warning);
    expect(rebooted.online, isTrue);
    // A response lost in transit must not create a second attendance event.
    expect((await connection.send(queuedScan))['ok'], true);
    await desk.sync();
    expect(desk.meeting(id)['status'], 'Closed');
    final summary = tally(desk.meetings);
    expect([summary.present, summary.absent, summary.rate()], [1, 1, 50.0]);
    expect(desk.meeting(id)['marks'][first]['source'], 'scan');
    expect(desk.meeting(id)['marks'][second]['source'], 'closure');
    expect(
      await sql(
        "select count(*) from attendify.attendance_records where session_id='$id';",
      ),
      '2',
    );
    await desk.act('manual', {
      'id': id,
      'generation': 1,
      'student_id': second,
      'reason': 'Documented excuse',
      'status': 'Excused',
      'version': 1,
      'session_status': 'Closed',
    });
    await settled(desk);
    expect(desk.queue, isEmpty, reason: desk.warning);
    await rebooted.sync();
    expect(tally(rebooted.meetings).excused, 1);
    expect(tally(rebooted.meetings).rate(), 100.0);
  });
}
