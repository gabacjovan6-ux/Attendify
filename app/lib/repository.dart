import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'storage_native.dart' if (dart.library.js_interop) 'storage_web.dart';
import 'domain.dart';

String message(Object error) {
  if (error is String) return error;
  if (error is TimeoutException) {
    return 'Operation timed out. Check storage and retry.';
  }
  return 'Could not complete this action. Check storage and permissions.';
}

/// A class workbook kept entirely on this device.
///
/// There is no remote service: every change is projected into the local
/// snapshot and persisted through the platform's local store.
class Book extends ChangeNotifier {
  final String owner;
  final Future<void> Function(String, String) save;
  final Future<String?> Function(String) read;
  Book(this.owner, {this.save = saveStore, this.read = loadStore});

  late RowData box;
  RowData get db => box['db'];
  RowData get settings => db['settings'];
  List<RowData> get people => rows(db['students']);
  List<RowData> get subjects => rows(db['subjects']);
  List<RowData> get meetings => rows(db['sessions']);
  List<RowData> get queue => rows(box['queue']);
  List<RowData> get history => rows(box['history']);
  String get device => box['device'];
  RowData person(String id) => findRow(people, id);
  RowData subject(String id) => findRow(subjects, id);
  RowData meeting(String id) => findRow(meetings, id);
  List<String> activeRoster(RowData s) =>
      roster(s).where((i) => person(i)['archived'] != true).toList();
  void refresh() {
    notifyListeners();
  }

  Future<void> start({bool polling = true}) async {
    final saved = await read(owner);
    box = saved != null
        ? jsonDecode(saved) as RowData
        : {
            'owner': owner,
            'device': uuid(),
            'db': sampleClass(),
            'queue': <RowData>[],
            'history': <RowData>[],
            'synced': 0,
            'reviews': <RowData>[],
            'last': null,
          };
    await persist(box);
  }

  Future<void> persist(RowData next) async {
    await save(owner, jsonEncode(next));
    box = next;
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
    final incoming = event(kind, data);
    await serial(() async {
      final next = clone(box);
      project(next['db'], incoming);
      await persist(next);
    });
  }

  Future<RowData> cards(List<String> ids) async {
    final selected = ids.toSet();
    return {
      for (final p in people)
        if (selected.contains(p['id']) &&
            p['sampleProof'] != null &&
            hasActiveCard(p))
          p['id'] as String: p['sampleProof'],
    };
  }

  String backup() => jsonEncode({'version': 1, 'owner': owner, 'box': box});

  Future<void> restore(String input) async {
    final obj = jsonDecode(input);
    if (obj['owner'] != owner ||
        obj['version'] != 1 ||
        obj['box']?['owner'] != owner) {
      throw 'Backup is for another class, account or version.';
    }
    await serial(() async {
      final other = obj['box'] as RowData;
      final next = clone(box);
      rows(other['db']['students']);
      rows(other['db']['subjects']);
      rows(other['db']['sessions']);
      next['db'] = other['db'];
      next['rollback'] = box['db'];
      await persist(next);
    });
  }
}
