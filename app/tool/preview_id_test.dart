// Run with flutter test tool/preview_id_test.dart from the app directory.
// Only the built-in fictional fixture is used. No network connection is needed.
import 'dart:io';

import 'package:attendify/domain.dart';
import 'package:attendify/id_card.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'card_checks.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'generate fictional student ID samples with the bundled fonts',
    () async {
      final inter = FontLoader('Inter')
        ..addFont(rootBundle.load('assets/Inter.ttf'));
      await inter.load();
      final p = rows(sampleClass()['students'])
          .firstWhere((s) => s['number'] == '26-1025');
      p['program'] = 'BSCS';
      final proof = p['sampleProof'] as String;
      final png = await cardImage(p, proof, false);
      checkCardImage(png, proof, 'sample.png');
      final dir = Directory('../deliverables')..createSync(recursive: true);
      await File('${dir.path}/Attendify-QR-ID.png').writeAsBytes(png);
      await File('${dir.path}/Attendify-QR-ID.pdf')
          .writeAsBytes(await cardsPdf([p], {p['id']: proof}));
    },
  );
}
