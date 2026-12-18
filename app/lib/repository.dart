import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'storage_native.dart' if (dart.library.js_interop) 'storage_web.dart';
import 'domain.dart';

class DeviceSession extends LocalStorage implements GotrueAsyncStorage {
  final String project;
  const DeviceSession(this.project);
  static const _tokenKey = 'supabase.auth.token';
  String get _session => 'attendify.auth.$project';
  @override
  Future<String?> getItem({required String key}) =>
      readSecret('$_session.$key');
  @override
  Future<void> setItem({required String key, required String value}) =>
      writeSecret('$_session.$key', value);
  @override
  Future<void> removeItem({required String key}) =>
      writeSecret('$_session.$key', null);
  @override
  Future<void> initialize() async {}
  @override
  Future<String?> accessToken() async =>
      await readSecret(_session) ?? await getItem(key: _tokenKey);
  @override
  Future<bool> hasAccessToken() async => await accessToken() != null;
  @override
  Future<void> persistSession(String persistSessionString) async {
    await writeSecret(_session, persistSessionString);
    await setItem(key: _tokenKey, value: persistSessionString);
  }
  @override
  Future<void> removePersistedSession() async {
    await writeSecret(_session, null);
    await removeItem(key: _tokenKey);
  }

  Future<void> clear() => removePersistedSession();
}

abstract interface class Remote {
  Future<RowData> snapshot(String device);
  Future<RowData> send(RowData event);
  Future<RowData> cards(List<String> ids);
}

class Cloud implements Remote {
  final String id;
  Cloud(this.id);
  Future<RowData> rpc(String name, RowData params) async {
    final response = await Supabase.instance.client
        .rpc('attendify_$name', params: {'c': id, ...params})
        .timeout(const Duration(seconds: 15));
    return Map<String, dynamic>.from(response as Map);
  }

  @override
  Future<RowData> snapshot(String device) =>
      rpc('snapshot', {'device': device});
  @override
  Future<RowData> send(RowData event) => rpc('apply', {'e': event});
  @override
  Future<RowData> cards(List<String> ids) async {
    final results = <String, dynamic>{};
    for (var i = 0; i < ids.length; i += 500) {
      results.addAll(
        await rpc('cards', {'ids': ids.skip(i).take(500).toList()}),
      );
    }
    return results;
  }
}

String message(Object error) {
  if (error is String) return error;
  if (error is PostgrestException) {
    if (error.code == 'PGRST202') {
      return 'Attendify tables are missing. Run Attendify-database.sql in the project SQL Editor.';
    }
    if (error.code == '23505') {
      return 'Duplicate value. Check the number, subject code or meeting time.';
    }
    if (error.code == 'P0001' || error.code == '42501') return error.message;
    return 'Database rejected the change (${error.code}). Check the record or sign in again.';
  }
  if (error is AuthException) return error.message;
  if (error is TimeoutException) {
    return 'Connection timed out. Check the internet and retry.';
  }
  return 'Could not complete this action. Check storage, permissions and connection.';
}

class Book extends ChangeNotifier {
  final String owner;
  final Remote? remote;
  final Future<void> Function(String, String) save;
  final Future<String?> Function(String) read;
  Book(this.owner, this.remote, {this.save = saveStore, this.read = loadStore});
  bool get demo => remote == null;
  late RowData box;
  RowData get db => box['db'];
  RowData get settings => db['settings'];
  List<RowData> get people => rows(db['students']);
  List<RowData> get subjects => rows(db['subjects']);
  List<RowData> get meetings => rows(db['sessions']);
  List<RowData> get queue => rows(box['queue']);
  List<RowData> get history => rows(box['history']);
  bool online = false, working = false, locked = false;
  String? warning;
  Timer? _timer;
  bool _disposed = false;
  int _revision = 0;
  bool get stale =>
      !demo &&
      (box['last'] == null ||
          DateTime.now().difference(DateTime.parse(box['last'])).inHours >= 24);
  bool get conflict => box['conflict'] != null;
  String get device => box['device'];
  RowData person(String id) => findRow(people, id);
  RowData subject(String id) => findRow(subjects, id);
  RowData meeting(String id) => findRow(meetings, id);
  List<String> activeRoster(RowData s) =>
      roster(s).where((i) => person(i)['archived'] != true).toList();
  void refresh() {
    if (!_disposed) notifyListeners();
  }

  Future<void> start({bool polling = true}) async {
    final saved = await read(owner);
    box = saved != null
        ? jsonDecode(saved)
        : {
            'owner': owner,
            'device': uuid(),
            'db': demo ? sampleClass() : null,
            'queue': <RowData>[],
            'history': <RowData>[],
            'synced': 0,
            'reviews': [],
            'last': null,
          };
    if (demo) {
      await persist(box);
    } else {
      await sync();
      if (locked) throw 'Access denied. Contact the class administrator.';
      if (box['db'] == null) throw warning ?? 'This class has not been downloaded. Connect to the internet first.';
      if (polling) {
        _timer = Timer.periodic(
          const Duration(seconds: 30),
          (_) => unawaited(sync()),
        );
      }
    }
  }

  Future<void> persist(RowData next) async {
    await save(owner, jsonEncode(next));
    box = next;
    _revision++;
    refresh();
  }

  Future<void> _writes = Future.value();
  Future<T> serial<T>(Future<T> Function() f) {
    final c = Completer<T>();
    _writes = _writes.then((_) async {
      try {
        c.complete(await f());
      } catch (e, stack) {
        c.completeError(e, stack);
      }
    });
    return c.future;
  }

  RowData event(String kind, RowData data) => {
    'device': device,
    'event': uuid(),
    'kind': kind,
    'at': now(),
    'data': data,
  };
  Future<void> act(String kind, RowData data) async {
    if (locked) throw 'Access revoked.';
    final incoming = event(kind, data);
    final local =
        demo ||
        (!kIsWeb &&
            ['session', 'open', 'scan', 'manual', 'close'].contains(kind));
    if (local) {
      await serial(() async {
        if (locked) throw 'Access revoked.';
        if (!demo && conflict) {
          throw 'Review the sync conflict before making further changes.';
        }
        if (stale && kind == 'scan') throw 'The roster is over a day old. Refresh or record manually with a reason.';
        final next = clone(box);
        project(next['db'], incoming);
        if (!demo) rows(next['queue']).add(incoming);
        await persist(next);
      });
      if (!demo) unawaited(sync());
    } else {
      if (queue.isNotEmpty) {
        await sync();
        if (queue.isNotEmpty) throw 'Synchronize pending changes first.';
      }
      await serial(() async {
        if (queue.isNotEmpty || locked) throw 'Review pending changes first.';
        final result = await remote!.send(incoming);
        try {
          final snapshot = await remote!.snapshot(device);
          await persist({
            ...box,
            'db': snapshot,
            'last': now(),
            'synced': box['synced'] + 1,
          });
          online = true;
          warning = null;
        } catch (_) {
          throw 'Server accepted the change. Refresh to download its result.';
        }
        if (result['duplicate'] == true) {
          throw 'Already recorded as ${(result['status'] ?? 'Present').toString().toUpperCase()}. Original time ${clock(result["time"])}.';
        }
      });
    }
  }

  Future<RowData> cards(List<String> ids) async {
    if (locked) throw 'Access denied.';
    if (!demo) return remote!.cards(ids);
    final selected = ids.toSet();
    return {
      for (final p in people)
        if (selected.contains(p['id']) &&
            p['sampleProof'] != null &&
            hasActiveCard(p))
          p['id'] as String: p['sampleProof'],
    };
  }

  Future<void> sync() async {
    if (demo || working || locked || _disposed) return;
    working = true;
    refresh();
    try {
      if (conflict) {
        // Still check membership and device revocation during conflict review.
        await remote!.snapshot(device);
        online = true;
        return;
      }
      // Network I/O happens outside the local write lock. A lost reply simply
      // replays the original envelope on the next attempt.
      while (queue.isNotEmpty) {
        final e = queue.first;
        final ack = await remote!.send(e);
        await serial(() async {
          if (queue.isEmpty || queue.first['event'] != e['event']) return;
          final next = clone(box);
          rows(next['queue']).removeAt(0);
          next['synced']++;
          next['failed'] = 0;
          rows(next['history']).insert(0, {
            'event': e['event'],
            'at': now(),
            'result': ack['duplicate'] == true
                ? 'Duplicate · ${stamp(ack["time"])}'
                : 'Accepted',
          });
          await persist(next);
        });
      }
      final snapshotRevision = _revision;
      final snapshot = await remote!.snapshot(device);
      await serial(() async {
        // An older background pull must not overwrite a more recent transaction.
        if (queue.isEmpty && _revision == snapshotRevision && !_disposed) {
          await persist({
            ...box,
            'db': snapshot,
            'last': now(),
            'failed': 0,
            'conflict': null,
          });
        }
        online = true;
        warning = null;
      });
    } catch (e) {
      online = e is PostgrestException;
      warning = message(e);
      if (e is PostgrestException && e.code == '42501') {
        locked = true;
      }
      try {
        await serial(() async {
          if (queue.isEmpty) return;
          final next = clone(box);
          next['failed'] = 1;
          if (e is PostgrestException &&
              ['P0001', '23505', '23503', '23514'].contains(e.code)) {
            next['conflict'] = message(e);
          }
          final hist = rows(next['history']);
          if (hist.isEmpty || hist.first['result'] != warning) {
            hist.insert(0, {
              'event': queue.first['event'],
              'at': now(),
              'result': warning,
            });
          }
          await persist(next);
        });
      } catch (_) {
        warning = 'Local storage error. Pending changes remain on this device.';
      }
    } finally {
      working = false;
      refresh();
    }
  }

  Future<void> resolve(String reason) async {
    if (!conflict || reason.trim().isEmpty || locked) {
      throw 'Enter a reason to resolve this conflict.';
    }
    await serial(() async {
      final e = event('resolve', {
        'reason': reason,
        'type': queue.first['event'],
      });
      await remote!.send(e);
      final current = await remote!.snapshot(device);
      final next = clone(box);
      (next['reviews'] as List).add({
        'at': now(),
        'reason': reason,
        'events': next['queue'],
        'snapshot': next['db'],
      });
      next.addAll({
        'db': current,
        'last': now(),
        'queue': [],
        'conflict': null,
        'failed': 0,
      });
      await persist(next);
    });
  }

  String backup() => jsonEncode({'version': 1, 'owner': owner, 'box': box});
  Future<void> restore(String input) async {
    final obj = jsonDecode(input);
    if (obj['owner'] != owner ||
        obj['version'] != 1 ||
        obj['box']?['owner'] != owner) {
      throw 'Backup is for another class, account or version.';
    }
    if (working || queue.isNotEmpty) {
      throw 'Wait for synchronization and resolve pending changes first.';
    }
    await serial(() async {
      if (queue.isNotEmpty) throw 'Pending changes need review first.';
      final other = obj['box'] as RowData;
      final next = clone(box);
      if (demo) {
        next['db'] = other['db'];
        rows(next['db']['students']);
        rows(next['db']['subjects']);
        rows(next['db']['sessions']);
      } else {
        if (kIsWeb) throw 'Restore the encrypted device queue on Android.';
        final current = await remote!.snapshot(device);
        next['db'] = current;
        // Original device IDs and event IDs must survive replay. A revoked
        // device requires operator review and cannot be silently substituted.
        next['queue'] = other['queue'];
        next['reviews'] = [...next['reviews'], ...other['reviews']];
        if (rows(next['queue']).isNotEmpty) next['db'] = other['db'];
      }
      next['rollback'] = box['db'];
      await persist(next);
    });
    await sync();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
