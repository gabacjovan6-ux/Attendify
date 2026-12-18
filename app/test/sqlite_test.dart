import 'dart:convert';
import 'dart:io';

import 'package:attendify/domain.dart';
import 'package:attendify/storage_native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('SQLite stores an encrypted snapshot and ordered queue atomically, scoped to the owner', () async {
    FlutterSecureStorage.setMockInitialValues({});
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('attendify-sqlite-');
    await databaseFactory.setDatabasesPath(dir.path);
    final owner = uuid();
    final state = {
      'db': sampleClass(),
      'queue': [
        {'event': 'a', 'proof': 'private-evidence'},
        {'event': 'b'},
      ],
      'history': [
        {'result': 'confirmed'},
      ],
    };
    final original = jsonEncode(state);
    await saveStore(owner, original);
    expect(jsonDecode((await loadStore(owner))!), equals(state));
    expect(await loadStore('another-account'), isNull);
    final file = File('${dir.path}/attendify.db');
    expect(await file.exists(), isTrue);
    final encoded = latin1.decode(await file.readAsBytes());
    expect(encoded.contains('Amara Flores'), isFalse);
    expect(encoded.contains('private-evidence'), isFalse);
    // The repeated primary key fails after the new projection was written.
    final invalid = jsonEncode({
      'db': {},
      'queue': [
        {'event': 'a'},
        {'event': 'a'},
      ],
      'history': [],
    });
    await expectLater(saveStore(owner, invalid), throwsA(anything));
    expect(jsonDecode((await loadStore(owner))!), equals(state));
  });
}
