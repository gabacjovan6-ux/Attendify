import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:sqflite/sqflite.dart';

import 'vault.dart';

const _secure = FlutterSecureStorage();
Future<String?> readProject() => readSecret('attendify.project.v1');
Future<void> writeProject(String? value) =>
    writeSecret('attendify.project.v1', value);
Future<String?> readSecret(String key) => _secure.read(key: key);
Future<void> writeSecret(String key, String? value) =>
    _secure.write(key: key, value: value);
Future<Database>? _opening;
Future<Database> _db() => _opening ??= _open();
Future<Database> _open() async {
  final path = await getDatabasesPath();
  return openDatabase(
    '$path/attendify.db',
    version: 1,
    onCreate: (db, _) async {
      await db.execute(
        'CREATE TABLE snapshots(owner TEXT PRIMARY KEY, payload TEXT NOT NULL)',
      );
      await db.execute(
        'CREATE TABLE outbox(owner TEXT, event TEXT, position INTEGER, payload TEXT NOT NULL, PRIMARY KEY(owner,event))',
      );
      await db.execute(
        'CREATE TABLE sync_history(owner TEXT PRIMARY KEY,payload TEXT NOT NULL)',
      );
    },
  );
}

Future<List<int>> _key(String owner, {bool create = false}) async {
  final label = 'db.$owner';
  var k = await readSecret(label);
  if (k == null) {
    if (!create) throw 'The local encryption key is missing. Restore your encrypted backup.';
    k = base64Encode(randomBytes(32));
    await writeSecret(label, k);
  }
  return base64Decode(k);
}

Future<String?> loadStore(String owner) async {
  final db = await _db();
  return db.transaction((tx) async {
    final rows = await tx.query(
      'snapshots',
      where: 'owner=?',
      whereArgs: [owner],
    );
    if (rows.isEmpty) return null;
    final key = await _key(owner);
    final obj = jsonDecode(
      await unseal(rows.single['payload'] as String, key, owner),
    );
    final commands = await tx.query(
      'outbox',
      where: 'owner=?',
      whereArgs: [owner],
      orderBy: 'position',
    );
    obj['queue'] = [
      for (final r in commands)
        jsonDecode(
          await unseal(r['payload'] as String, key, '$owner/${r["event"]}'),
        ),
    ];
    final hist = await tx.query(
      'sync_history',
      where: 'owner=?',
      whereArgs: [owner],
    );
    obj['history'] = jsonDecode(
      await unseal(hist.single['payload'] as String, key, '$owner/history'),
    );
    return jsonEncode(obj);
  });
}

Future<void> saveStore(String owner, String data) async {
  final db = await _db();
  final key = await _key(owner, create: true);
  final obj = jsonDecode(data) as Map;
  final queue = obj.remove('queue') as List;
  final history = obj.remove('history');
  final body = await seal(jsonEncode(obj), key, owner);
  final events = [
    for (final e in queue)
      await seal(jsonEncode(e), key, '$owner/${e["event"]}'),
  ];
  final hist = await seal(jsonEncode(history), key, '$owner/history');
  await db.transaction((tx) async {
    await tx.insert('snapshots', {
      'owner': owner,
      'payload': body,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await tx.insert('sync_history', {
      'owner': owner,
      'payload': hist,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await tx.delete('outbox', where: 'owner=?', whereArgs: [owner]);
    for (int i = 0; i < queue.length; i++) {
      await tx.insert('outbox', {
        'owner': owner,
        'event': queue[i]['event'],
        'position': i,
        'payload': events[i],
      });
    }
  });
}

Future<String?> readNotice() => readSecret('attendify.notice.v1');
Future<void> writeNotice(String value) =>
    writeSecret('attendify.notice.v1', value);
