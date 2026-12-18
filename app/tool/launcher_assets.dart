// Compile the square logo from the supplied 1200 x 630 brand sheet to platform resources.
import 'dart:io';

import 'package:image/image.dart' as im;

void main() {
  final sheet = im.decodeJpg(
    File('assets/brand-source.jpg').readAsBytesSync(),
  )!;
  final side = (sheet.height * 428 / 630).round();
  final mark = im.copyCrop(
    sheet.convert(numChannels: 4),
    x: (sheet.width - side) ~/ 2,
    y: (sheet.height - side) ~/ 2,
    width: side,
    height: side,
    radius: side * .235,
  );
  void write(String path, int size) {
    final image = im.copyResize(
      mark,
      width: size,
      height: size,
      interpolation: im.Interpolation.average,
    );
    File(path)
      ..createSync(recursive: true)
      ..writeAsBytesSync(im.encodePng(image));
  }

  write('assets/brand.png', side);
  for (final pair in {
    'mdpi': 48,
    'hdpi': 72,
    'xhdpi': 96,
    'xxhdpi': 144,
    'xxxhdpi': 192,
  }.entries) {
    write(
      'android/app/src/main/res/mipmap-${pair.key}/ic_launcher.png',
      pair.value,
    );
  }
  for (final n in [192, 512]) {
    write('web/icons/Icon-$n.png', n);
  }
  write('web/favicon.png', 64);
}
