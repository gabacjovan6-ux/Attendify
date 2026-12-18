import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as im;
import 'package:pretty_qr_code/pretty_qr_code.dart';

// Check the actual decoded pixels, including the four-module white border.
// This catches swaps within a ZIP even when every entry is a valid QR image.
im.Image checkCardImage(Uint8List bytes, String proof, String name) {
  final jpg = name.endsWith('.jpg');
  final header = ByteData.sublistView(bytes);
  if (jpg) {
    expect(header.getUint8(13), 1);
    expect([header.getUint16(14), header.getUint16(16)], [300, 300]);
  } else {
    expect(header.getUint32(37), 0x70485973); // pHYs
    expect([header.getUint32(41), header.getUint32(45)], [11811, 11811]);
    expect(header.getUint8(49), 1);
  }
  final image = (jpg ? im.decodeJpg(bytes) : im.decodePng(bytes))!;
  expect([image.width, image.height], [638, 1011], reason: name);
  final qr = QrImage(
    QrCode.fromData(data: proof, errorCorrectLevel: QrErrorCorrectLevel.M),
  );
  final n = qr.moduleCount;
  final width = 496 ~/ (n + 8);
  final side = n * width;
  final left = 319 - side ~/ 2, top = 365 - side ~/ 2;
  final margin = 4 * width;
  for (var y = -margin; y < side + margin; y++) {
    for (var x = -margin; x < side + margin; x++) {
      if (x >= 0 && x < side && y >= 0 && y < side) continue;
      final pixel = image.getPixel(left + x, top + y);
      // Allow slight JPEG compression artifacts beside the outer modules.
      final minWhite = jpg ? 224 : 255;
      if (pixel.r < minWhite || pixel.g < minWhite || pixel.b < minWhite) {
        fail('QR margin is not white in $name at ${left + x}, ${top + y}');
      }
    }
  }
  for (var row = 0; row < n; row++) {
    for (var col = 0; col < n; col++) {
      final pixel = image.getPixel(
        left + col * width + width ~/ 2,
        top + row * width + width ~/ 2,
      );
      final dark = qr.isDark(row, col);
      if (dark ? pixel.luminance > 32 : pixel.luminance < 223) {
        fail('Unexpected QR module in $name at row $row, column $col');
      }
    }
  }
  return image;
}
