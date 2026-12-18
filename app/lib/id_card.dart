import 'dart:math' as math;
import 'dart:typed_data' show BytesBuilder;
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as im;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pretty_qr_code/pretty_qr_code.dart';

import 'domain.dart';

const _deep = Color(0xff365777), _ink = Color(0xff263445);
const idCardWidth = 638, idCardHeight = 1011;
const cardMmWidth = 53.98, cardMmHeight = 85.60;
const _cw = cardMmWidth * PdfPageFormat.mm,
    _ch = cardMmHeight * PdfPageFormat.mm;
const _sx = _cw / idCardWidth, _sy = _ch / idCardHeight;

String cardBase(RowData p) {
  final clean = p['number'].toString().trim().replaceAll(
    RegExp(r'[^a-zA-Z0-9_-]+'),
    '_',
  );
  return 'Attendify_$clean';
}

// Reuse previews across routine syncs only if the printed information and
// credential are unchanged. The repository replaces rows on each update.
Object cardIdentity(RowData p) => (
  p['id'],
  p['digest'],
  p['expires'],
  p['name'],
  p['number'],
  p['email'],
  p['program'],
  p['year_level'],
  p['section'],
);

String cardClassLine(RowData p) {
  String field(String key) =>
      (p[key] ?? '').toString().trim().replaceAll(RegExp(r'\s+'), ' ');
  final program = field('program').toUpperCase();
  final year = field('year_level').toUpperCase();
  final match = RegExp(
    r'^(?:YEAR(?: LEVEL)?\s*)?(\d+)(?:ST|ND|RD|TH)?(?:\s*(?:YEAR|YR))?$',
  ).firstMatch(year);
  final level = match?.group(1) ?? year;
  final section = field('section')
      .toUpperCase()
      .replaceFirst(RegExp(r'^SEC(?:TION)?\b[. :\-]*'), '');
  return '$program $level$section'.trim();
}

const _badgeY = 712.0;
double _badgeWidth(String text) =>
    (text.runes.length * 19.0 + 48).clamp(184.0, 548.0);

void checkCardSelection(List<RowData> selected, List<RowData> current) {
  final active = {
    for (final p in current.where(hasActiveCard)) cardIdentity(p),
  };
  if (selected.any((p) => !active.contains(cardIdentity(p)))) {
    throw 'Student details or cards changed. Review the selection and retry.';
  }
}

class _Line {
  final String text;
  final double center, y, w, h, font;
  final bool bold;
  final Color color;
  const _Line(
    this.text,
    this.y,
    this.w,
    this.h,
    this.font, {
    this.center = 319,
    this.bold = false,
    this.color = _deep,
  });
}

List<String> _wrap(String input, int limit, int lines) {
  final chars = input.runes.toList();
  final count = (chars.length / limit).ceil().clamp(1, lines);
  final result = <String>[];
  for (var i = count; i > 1; i--) {
    var n = (chars.length / i).ceil();
    for (var j = 0; j < n ~/ 3; j++) {
      if (chars[n - j] == 32) {
        n -= j;
        break;
      }
      if (n + j < chars.length && chars[n + j] == 32) {
        n += j;
        break;
      }
    }
    result.add(String.fromCharCodes(chars.take(n)).trim());
    chars.removeRange(0, n);
  }
  result.add(String.fromCharCodes(chars).trim());
  return result;
}

List<_Line> _labels(RowData p) {
  final name = _wrap(p['name'].toString().toUpperCase(), 23, 3);
  final email = _wrap(p['email'].toString(), 39, 3);
  final classLine = cardClassLine(p);
  return [
    const _Line(
      'attendify.',
      58,
      218,
      68,
      44,
      center: 358,
      bold: true,
      color: _ink,
    ),
    for (final (i, t) in name.indexed)
      _Line(
        t,
        655 + (i - (name.length - 1) / 2) * (72 / name.length),
        562,
        72 / name.length,
        42,
        bold: true,
      ),
    if (classLine.isNotEmpty)
      _Line(
        classLine,
        _badgeY,
        _badgeWidth(classLine) - 30,
        35,
        28,
        bold: true,
      ),
    const _Line('STUDENT ID', 767, 380, 24, 18, bold: true),
    _Line(p['number'].toString(), 802, 507, 43, 33, color: _ink, bold: true),
    const _Line('EMAIL', 854, 390, 22, 18, bold: true),
    for (final (i, t) in email.indexed)
      _Line(
        t,
        899 + (i - (email.length - 1) / 2) * (65 / email.length),
        558,
        65 / email.length,
        26,
        color: _ink,
      ),
    const _Line('attendify.', 970, 133, 40, 26, center: 340, bold: true),
  ];
}

ui.Image? _cachedLogo;
Future<ui.Image> _loadLogo() async {
  final codec = await ui.instantiateImageCodec(
    (await rootBundle.load('assets/brand.png')).buffer.asUint8List(),
  );
  try {
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
}

// All exports use the same card geometry. Draw solid, whole-pixel modules.
// Four blank modules on every side keep the blue brackets clear of the code.
Future<Uint8List> _render(
  RowData p,
  String code, {
  required bool labels,
}) async {
  if (!hasActiveCard(p) || code.isEmpty || digest(code) != p['digest']) {
    throw 'Card changed. Refresh and try again.';
  }
  final logo = _cachedLogo ??= await _loadLogo();
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawColor(const Color(0xffffffff), BlendMode.src);
  final fill = Paint()..color = const Color(0xffdcebfa);
  canvas.drawPath(
    Path()
      ..moveTo(0, 0)
      ..lineTo(638, 0)
      ..lineTo(638, 105)
      ..quadraticBezierTo(370, 76, 0, 115)
      ..close(),
    fill,
  );
  canvas.drawPath(
    Path()
      ..moveTo(0, 0)
      ..lineTo(196, 0)
      ..quadraticBezierTo(36, 42, 0, 115)
      ..close(),
    fill..color = const Color(0xffc1daf4),
  );
  canvas.drawPath(
    Path()
      ..moveTo(0, 931)
      ..quadraticBezierTo(250, 961, 638, 925)
      ..lineTo(638, 1011)
      ..lineTo(0, 1011)
      ..close(),
    fill..color = const Color(0xffdcebfa),
  );
  canvas.drawPath(
    Path()
      ..moveTo(464, 1011)
      ..quadraticBezierTo(545, 961, 638, 925)
      ..lineTo(638, 1011)
      ..close(),
    fill..color = const Color(0xffbed8f3),
  );
  void mark(double x, double y, double side) => canvas.drawImageRect(
    logo,
    Rect.fromLTWH(0, 0, logo.width.toDouble(), logo.height.toDouble()),
    Rect.fromLTWH(x, y, side, side),
    Paint()..filterQuality = FilterQuality.high,
  );
  mark(178, 27, 62);
  mark(238, 954, 32);
  final classLine = cardClassLine(p);
  if (classLine.isNotEmpty) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: const Offset(319, _badgeY),
          width: _badgeWidth(classLine),
          height: 40,
        ),
        const Radius.circular(20),
      ),
      fill..color = const Color(0xffd5e9ff),
    );
  }
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(46, 744, 546, 86),
      const Radius.circular(21),
    ),
    fill..color = const Color(0xffedf5fe),
  );
  final border = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 6
    ..strokeCap = StrokeCap.round
    ..color = const Color(0xffa9c9e8);
  for (final dx in [-1, 1]) {
    for (final dy in [-1, 1]) {
      canvas.save();
      canvas.translate(319, 365);
      canvas.scale(dx.toDouble(), dy.toDouble());
      // The clear square extends 248 px from the center. Turn the stroke
      // outside its corners so the rounded edge never crosses the margin.
      canvas.drawPath(
        Path()
          ..moveTo(205, 251)
          ..lineTo(249, 251)
          ..quadraticBezierTo(265, 251, 265, 235)
          ..lineTo(265, 191),
        border,
      );
      canvas.restore();
    }
  }
  final qr = QrImage(
    QrCode.fromData(data: code, errorCorrectLevel: QrErrorCorrectLevel.M),
  );
  final n = qr.moduleCount;
  final step = 496 ~/ (n + 8);
  final l = 319 - n * step ~/ 2, top = 365 - n * step ~/ 2;
  final black = Paint()
    ..color = const Color(0xff000000)
    ..isAntiAlias = false;
  for (var y = 0; y < n; y++) {
    for (var x = 0; x < n; x++) {
      if (qr.isDark(y, x)) {
        canvas.drawRect(
          Rect.fromLTWH(
            (l + x * step).toDouble(),
            (top + y * step).toDouble(),
            step.toDouble(),
            step.toDouble(),
          ),
          black,
        );
      }
    }
  }
  if (labels) {
    for (final spec in _labels(p)) {
      final tp = TextPainter(
        text: TextSpan(
          text: spec.text,
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: spec.font,
            fontWeight: spec.bold ? FontWeight.w700 : FontWeight.w500,
            color: spec.color,
          ),
        ),
        textDirection: ui.TextDirection.ltr,
      )..layout();
      final scale = math.min(
        1.0,
        math.min(spec.w / tp.width, spec.h / tp.height),
      );
      canvas.save();
      canvas.translate(
        spec.center - tp.width * scale / 2,
        spec.y - tp.height * scale / 2,
      );
      canvas.scale(scale);
      tp.paint(canvas, Offset.zero);
      canvas.restore();
      tp.dispose();
    }
  }
  final pic = recorder.endRecording();
  final image = await pic.toImage(idCardWidth, idCardHeight);
  try {
    return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer
        .asUint8List();
  } finally {
    image.dispose();
    pic.dispose();
  }
}

// PNG encodes density in pixels/metre, JPEG in dots/inch.
Uint8List _density(Uint8List png) {
  final c = ByteData(21)
    ..setUint32(0, 9)
    ..setUint32(4, 0x70485973)
    ..setUint32(8, 11811)
    ..setUint32(12, 11811)
    ..setUint8(16, 1);
  c.setUint32(17, getCrc32(c.buffer.asUint8List(4, 13)));
  return (BytesBuilder(copy: false)
        ..add(png.sublist(0, 33))
        ..add(c.buffer.asUint8List())
        ..add(png.sublist(33)))
      .takeBytes();
}

Future<Uint8List> cardImage(RowData p, String code, bool jpg) async {
  final png = await _render(p, code, labels: true);
  if (!jpg) return _density(png);
  final bytes = im.encodeJpg(im.decodePng(png)!, quality: 98);
  ByteData.sublistView(bytes)
    ..setUint8(13, 1)
    ..setUint16(14, 300)
    ..setUint16(16, 300);
  return bytes;
}

Future<Uint8List> cardsPdf(
  List<RowData> students,
  RowData codes, {
  bool? sheet,
  ValueChanged<int>? progress,
}) async {
  if (students.isEmpty) throw 'Select at least one active card.';
  final bulk = sheet ?? students.length > 1;
  final format = bulk ? PdfPageFormat.a4 : const PdfPageFormat(_cw, _ch);
  final regular = pw.Font.ttf(await rootBundle.load('assets/Report.ttf'));
  final bold = pw.Font.ttf(await rootBundle.load('assets/ReportBold.ttf'));
  final doc = pw.Document(
    theme: pw.ThemeData.withFont(base: regular, bold: bold),
  );
  final perPage = bulk ? 9 : 1;
  const gap = 4 * PdfPageFormat.mm;
  final left = bulk ? (format.width - 3 * _cw - 2 * gap) / 2 : 0.0;
  final top = bulk ? (format.height - 3 * _ch - 2 * gap) / 2 : 0.0;
  for (var base = 0; base < students.length; base += perPage) {
    final items = <pw.Widget>[];
    for (final (slot, p) in students.skip(base).take(perPage).indexed) {
      final x = left + (slot % 3) * (_cw + gap),
          y = top + (slot ~/ 3) * (_ch + gap);
      final bg = pw.MemoryImage(
        await _render(p, codes[p['id']], labels: false),
      );
      items.add(
        pw.Positioned(
          left: x,
          top: y,
          child: pw.SizedBox(
            width: _cw,
            height: _ch,
            child: pw.Stack(
              children: [
                pw.Image(bg, width: _cw, height: _ch, fit: pw.BoxFit.fill),
                for (final a in _labels(p))
                  pw.Positioned(
                    left: (a.center - a.w / 2) * _sx,
                    top: (a.y - a.h / 2) * _sy,
                    child: pw.SizedBox(
                      width: a.w * _sx,
                      height: a.h * _sy,
                      child: pw.Center(
                        child: pw.FittedBox(
                          fit: pw.BoxFit.scaleDown,
                          child: pw.Text(
                            a.text,
                            softWrap: false,
                            style: pw.TextStyle(
                              fontSize: a.font * _sy,
                              fontWeight: a.bold
                                  ? pw.FontWeight.bold
                                  : pw.FontWeight.normal,
                              color: a.color == _ink
                                  ? PdfColor.fromHex('#263445')
                                  : PdfColor.fromHex('#365777'),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
      if (bulk) {
        for (final right in [false, true]) {
          for (final bottom in [false, true]) {
            final cx = x + (right ? _cw : 0), cy = y + (bottom ? _ch : 0);
            items.add(
              pw.Positioned(
                left: cx + (right ? 1 : -5),
                top: cy - .15,
                child: pw.Container(
                  width: 4,
                  height: .3,
                  color: PdfColors.grey600,
                ),
              ),
            );
            items.add(
              pw.Positioned(
                left: cx - .15,
                top: cy + (bottom ? 1 : -5),
                child: pw.Container(
                  width: .3,
                  height: 4,
                  color: PdfColors.grey600,
                ),
              ),
            );
          }
        }
      }
      progress?.call(base + slot + 1);
    }
    doc.addPage(
      pw.Page(
        pageFormat: format,
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.SizedBox(
          width: format.width,
          height: format.height,
          child: pw.Stack(children: items),
        ),
      ),
    );
  }
  return doc.save();
}

Future<Uint8List> cardZip(
  List<RowData> students,
  RowData codes, {
  bool jpg = false,
  ValueChanged<int>? progress,
}) async {
  final archive = Archive();
  final used = <String>{};
  for (final (i, p) in students.indexed) {
    final base = cardBase(p);
    var name = base;
    var suffix = 1;
    while (!used.add(name.toLowerCase())) {
      name = '${base}_${suffix += 1}';
    }
    final data = await cardImage(p, codes[p['id']], jpg);
    archive.addFile(
      ArchiveFile('$name.${jpg ? "jpg" : "png"}', data.length, data),
    );
    progress?.call(i + 1);
    await Future<void>.delayed(Duration.zero);
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}
