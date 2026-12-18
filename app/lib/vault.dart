import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

final _cipher = AesGcm.with256bits();
List<int> randomBytes(int count) {
  final r = Random.secure();
  return List.generate(count, (_) => r.nextInt(256));
}

Future<String> seal(String input, List<int> key, String label) async {
  final box = await _cipher.encrypt(
    utf8.encode(input),
    secretKey: SecretKey(key),
    aad: utf8.encode(label),
  );
  return base64Encode(box.concatenation());
}

Future<String> unseal(String input, List<int> key, String label) async {
  final box = SecretBox.fromConcatenation(
    base64Decode(input),
    nonceLength: 12,
    macLength: 16,
  );
  return utf8.decode(
    await _cipher.decrypt(
      box,
      secretKey: SecretKey(key),
      aad: utf8.encode(label),
    ),
  );
}

Future<List<int>> _backupKey(String password, List<int> salt) async {
  if (password.length < 12) {
    throw 'Use a backup password of at least 12 characters.';
  }
  final k = await Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: 600000,
    bits: 256,
  ).deriveKeyFromPassword(password: password, nonce: salt);
  return k.extractBytes();
}

Future<Uint8List> protectBackup(String json, String password) async {
  final salt = randomBytes(16);
  final body = await seal(
    json,
    await _backupKey(password, salt),
    'attendify.backup.v1',
  );
  return Uint8List.fromList(utf8.encode('ATB1.${base64Encode(salt)}.$body'));
}

Future<String> readBackup(List<int> data, String password) async {
  final parts = utf8.decode(data).split('.');
  if (parts.length != 3 || parts.first != 'ATB1') throw 'Unrecognized backup.';
  try {
    return await unseal(
      parts.last,
      await _backupKey(password, base64Decode(parts[1])),
      'attendify.backup.v1',
    );
  } catch (_) {
    throw 'Incorrect password or damaged backup. No records changed.';
  }
}
