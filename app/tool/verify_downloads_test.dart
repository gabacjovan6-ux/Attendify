// Optional check of files saved by the app with an unmodified fictional class.
// Run separately from the unit tests. See docs/validation.md.
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:attendify/domain.dart';
import 'package:flutter_test/flutter_test.dart';

import 'card_checks.dart';

void checkPdf(File file, int pages, double width, double height) {
  final body = latin1.decode(file.readAsBytesSync());
  expect(body, startsWith('%PDF'));
  expect(body, contains('/FontFile2'));
  final boxes = RegExp(
    r'/MediaBox\s*\[\s*0(?:\.0+)?\s+0(?:\.0+)?\s+([\d.]+)\s+([\d.]+)',
  ).allMatches(body);
  expect(boxes.length, pages, reason: file.path);
  for (final box in boxes) {
    expect(double.parse(box[1]!) * 25.4 / 72, closeTo(width, .005));
    expect(double.parse(box[2]!) * 25.4 / 72, closeTo(height, .005));
  }
}

void main() {
  final students = rows(sampleClass()['students']);
  final folder = Platform.environment['ATTENDIFY_CARD_DOWNLOADS'];
  File download(String name) {
    if (folder == null || folder.isEmpty) {
      fail('Set ATTENDIFY_CARD_DOWNLOADS to the folder of demo exports.');
    }
    return File('$folder/$name');
  }

  test('individual demo downloads match the first student', () {
    final first = students.first;
    final base = 'Attendify_${first["number"]}';
    for (final ext in ['png', 'jpg']) {
      final name = '$base.$ext';
      checkCardImage(
        download(name).readAsBytesSync(),
        first['sampleProof'],
        name,
      );
    }
    checkPdf(download('$base.pdf'), 1, 53.98, 85.60);
  });

  test('all active demo downloads contain the right QR for each number', () {
    final day = Platform.environment['ATTENDIFY_CARD_DATE'] ?? today();
    for (final ext in ['png', 'jpg']) {
      final path = download('Attendify_cards_${ext}_$day.zip');
      final zip = ZipDecoder().decodeBytes(
        path.readAsBytesSync(),
        verify: true,
      );
      expect(zip.files.length, students.length);
      for (final student in students) {
        final name = 'Attendify_${student["number"]}.$ext';
        final file = zip.findFile(name);
        expect(file, isNotNull, reason: name);
        checkCardImage(file!.content, student['sampleProof'], name);
      }
    }
    checkPdf(
      download('Attendify_cards_$day.pdf'),
      (students.length / 9).ceil(),
      210,
      297,
    );
  });
}
