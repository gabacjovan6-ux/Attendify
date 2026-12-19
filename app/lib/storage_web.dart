import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

// Local-only web storage: class records live in this browser's IndexedDB.
// localStorage is a fallback when IndexedDB is unavailable. Nothing is sent to
// a server.
const _dbName = 'attendify';
const _store = 'records';
const _recordPrefix = 'attendify.local.v1.';

web.IDBDatabase? _opened;

Future<web.IDBDatabase?> _database() async {
  final existing = _opened;
  if (existing != null) return existing;
  final done = Completer<web.IDBDatabase?>();
  final request = web.window.indexedDB.open(_dbName, 1);
  request.onupgradeneeded = ((web.Event _) {
    final db = request.result! as web.IDBDatabase;
    if (!db.objectStoreNames.contains(_store)) db.createObjectStore(_store);
  }).toJS;
  request.onsuccess = ((web.Event _) {
    final db = request.result! as web.IDBDatabase;
    _opened = db;
    if (!done.isCompleted) done.complete(db);
  }).toJS;
  request.onerror = ((web.Event _) {
    if (!done.isCompleted) done.complete(null);
  }).toJS;
  return done.future;
}

Future<String?> readSecret(String key) async =>
    web.window.sessionStorage.getItem(key);
Future<void> writeSecret(String key, String? value) async {
  if (value == null) {
    web.window.sessionStorage.removeItem(key);
  } else {
    web.window.sessionStorage.setItem(key, value);
  }
}

Future<String?> loadStore(String owner) async {
  final db = await _database();
  if (db == null) {
    return web.window.localStorage.getItem('$_recordPrefix$owner');
  }
  final done = Completer<String?>();
  final request = db
      .transaction(_store.toJS, 'readonly')
      .objectStore(_store)
      .get(owner.toJS);
  request.onsuccess = ((web.Event _) {
    final value = request.result;
    done.complete(value == null ? null : (value as JSString).toDart);
  }).toJS;
  request.onerror = ((web.Event _) {
    done.completeError('IndexedDB read failed');
  }).toJS;
  return done.future;
}

Future<void> saveStore(String owner, String data) async {
  final db = await _database();
  if (db == null) {
    web.window.localStorage.setItem('$_recordPrefix$owner', data);
    return;
  }
  final done = Completer<void>();
  final request = db
      .transaction(_store.toJS, 'readwrite')
      .objectStore(_store)
      .put(data.toJS, owner.toJS);
  request.onsuccess = ((web.Event _) {
    if (!done.isCompleted) done.complete();
  }).toJS;
  request.onerror = ((web.Event _) {
    if (!done.isCompleted) done.completeError('IndexedDB write failed');
  }).toJS;
  await done.future;
}

Future<String?> readNotice() async =>
    web.window.localStorage.getItem('attendify.notice.v1');
Future<void> writeNotice(String value) async =>
    web.window.localStorage.setItem('attendify.notice.v1', value);
