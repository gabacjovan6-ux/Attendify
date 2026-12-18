// Run "flutter test tool/sample_card_test.dart" from app/ to export the demo card.
import 'dart:io';

import 'package:attendify/domain.dart';
import 'package:attendify/id_card.dart';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as im;

import 'card_checks.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('export and check the fictional Database Management QR card', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await (FontLoader(
        'Inter',
      )..addFont(rootBundle.load('assets/Inter.ttf'))).load();
      final db = sampleClass();
      final student = rows(db['students'])
          .singleWhere((p) => p['number'] == '26-1025');
      final code = student['sampleProof'] as String;
      final session = rows(db['sessions'])
          .singleWhere((s) => s['status'] == 'Open');
      expect(identify(db, session, code), student['id']);
      final bytes = await cardImage(student, code, false);
      final png = checkCardImage(bytes, code, 'Kai-Domingo-demo-card.png');
      final jpg = await cardImage(student, code, true);
      checkCardImage(jpg, code, 'Attendify_26-1025.jpg');
      final folder = Directory('../deliverables')..createSync(recursive: true);
      await File('${folder.path}/Kai-Domingo-demo-card.png')
          .writeAsBytes(bytes);
      await File('${folder.path}/Attendify_26-1025.jpg').writeAsBytes(jpg);
      final list = rows(db['students']).skip(24).take(9).toList();
      final proofs = {
        for (final p in list) p['id'].toString(): p['sampleProof'],
      };
      await File('${folder.path}/Attendify_26-1025.pdf')
          .writeAsBytes(await cardsPdf([student], proofs));
      await File('${folder.path}/Demo-cards-A4.pdf')
          .writeAsBytes(await cardsPdf(list, proofs));
      // Supply the actual exported card to the Android emulator's rear camera.
      final scene = im.Image(width: 1280, height: 960);
      im.fill(scene, color: im.ColorRgb8(255, 255, 255));
      im.compositeImage(
        scene,
        im.copyResize(
          png,
          width: 454,
          height: 720,
          interpolation: im.Interpolation.average,
        ),
        dstX: 133,
        dstY: 120,
      );
      await File('${Directory.systemTemp.path}/attendify-id-camera.png')
          .writeAsBytes(im.encodePng(scene));
    });
  });
}
