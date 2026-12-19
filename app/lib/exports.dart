import 'dart:convert';
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:excel_community/excel_community.dart' as xl;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'domain.dart';
export 'id_card.dart';

Future<void> download(String filename, List<int> data, String type) async {
  await FilePicker.saveFile(
    fileName: filename,
    bytes: Uint8List.fromList(data),
    mimeType: type,
  );
}

Future<Uint8List?> chooseFile() async {
  final files = await FilePicker.pickFiles();
  if (files.isEmpty) return null;
  final bytes = await files.first.readAsBytes();
  if (bytes.length > 30000000) throw 'Choose a file smaller than 30 MB.';
  return bytes;
}

typedef Grid = List<List<dynamic>>;
String safeText(dynamic value) {
  final text = value?.toString() ?? '';
  return RegExp(r'^[\s]*[=+@-]').hasMatch(text) ? "'$text" : text;
}

Uint8List csvBytes(Grid grid) => Uint8List.fromList(
  utf8.encode(
    '\ufeff${csv.encode(grid.map((r) => r.map(safeText).toList()).toList())}',
  ),
);
const template = [
  'full_name',
  'student_id',
  'program',
  'year_level',
  'section',
];
Grid studentGrid(List<RowData> students) => [
  template,
  for (final p in students) [for (final f in studentFields) p[f] ?? ''],
];
({List<RowData> people, List<String> errors}) parseStudents(
  List<int> data,
  List<RowData> current,
) {
  final list = csv.decode(utf8.decode(data).replaceFirst('\ufeff', ''));
  if (list.isEmpty || list.first.join(',').trim() != template.join(',')) {
    throw 'Use the student CSV template and keep the header unchanged.';
  }
  if (list.length > 1001) throw 'Import a maximum of 1,000 students at once.';
  final result = <RowData>[];
  final errors = <String>[];
  for (final (i, r) in list.skip(1).indexed) {
    if (r.join().trim().isEmpty) continue;
    try {
      if (r.length != template.length) throw 'Expected five columns.';
      final p = <String, dynamic>{
        'id': uuid(),
        for (final (j, f) in studentFields.indexed) f: r[j].toString().trim(),
      };
      validateStudent(p, [...current, ...result]);
      result.add(p);
    } catch (e) {
      errors.add('Row ${i + 2} - $e');
    }
  }
  if (result.isEmpty && errors.isEmpty) throw 'No student rows found.';
  return (people: result, errors: errors);
}

const reportKinds = [
  'Subject summary',
  'Individual student',
  'Complete class',
  'Monthly attendance',
  'Semester attendance',
  'Absence monitoring',
  'Session summary',
];

class Report {
  final List<RowData> sessions, students, subjects;
  final RowData settings;
  final String type, period;
  final bool include;
  Report(
    this.sessions,
    this.students,
    this.subjects,
    this.settings,
    this.type,
    this.period,
    this.include,
  );
  Tally get totals => tally(sessions);
  String get denominator => include ? 'Including excused' : 'Excluding excused';
  List<String> get summaryCols => [
    'Present',
    'Late',
    'Absent',
    'Excused',
    'Rate (%)',
  ];
  RowData subject(RowData s) => findRow(subjects, s['subject_id']);
  List<RowData> get members => students
      .where((p) => sessions.any((s) => roster(s).contains(p['id'])))
      .toList();
  Grid get individual => [
    ['Student', 'Number', ...summaryCols],
    for (final p in members)
      [
        p['name'],
        p['number'],
        ...tally(sessions, student: p['id']).columns(include),
      ],
  ];
  Grid get history => [
    ['Date', 'Subject', 'Start', ...summaryCols],
    for (final s in sessions)
      [
        s['day'],
        subject(s)['code'],
        clock(s['start_at']),
        ...tally([s]).columns(include),
      ],
  ];
  Grid get absence {
    final list = <List<dynamic>>[
      ['Student', 'Number', 'Subject', 'Absences', 'Dates', 'Rate (%)'],
    ];
    for (final sub in subjects) {
      final ms = sessions.where((s) => s['subject_id'] == sub['id']);
      for (final p in members) {
        final dates = ms
            .where((s) => s['marks'][p['id']]?['status'] == 'Absent')
            .map((s) => s['day'])
            .toList();
        if (dates.isNotEmpty) {
          list.add([
            p['name'],
            p['number'],
            sub['code'],
            dates.length,
            dates.join(', '),
            tally(ms, student: p['id']).columns(include).last,
          ]);
        }
      }
    }
    return list;
  }

  Grid get subjectStats => [
    ['Subject', 'Sessions', ...summaryCols],
    for (final sub in subjects)
      if (sessions.any((s) => s['subject_id'] == sub['id']))
        [
          sub['name'],
          ..._summary(sessions.where((s) => s['subject_id'] == sub['id'])),
        ],
  ];
  List<dynamic> _summary(Iterable<RowData> list) {
    final t = tally(list);
    return [t.completed, ...t.columns(include)];
  }

  Grid get details => [
    ['Date', 'Subject', 'Number', 'Student', 'Status', 'Recorded at'],
    for (final s in sessions)
      for (final p in members)
        if (s['marks'][p['id']] != null)
          [
            s['day'],
            subject(s)['code'],
            p['number'],
            p['name'],
            s['marks'][p['id']]['status'],
            stamp(s['marks'][p['id']]['recorded_at']),
          ],
  ];
  Grid get primary => switch (type) {
    'Subject summary' => subjectStats,
    'Absence monitoring' => absence,
    'Individual student' || 'Session summary' => details,
    'Monthly attendance' || 'Semester attendance' => history,
    _ => individual,
  };
  Map<String, Grid> get sheets => {
    'Attendance Summary': [
      ['Report', 'Scope', 'Students', 'Sessions', ...summaryCols],
      [type, '$period Â· $denominator', members.length, ..._summary(sessions)],
    ],
    'Student Attendance Records': details,
    'Absence Monitoring': absence,
    'Attendance History': history,
    'Subject Statistics': subjectStats,
  };
}

Uint8List workbook(Report report) {
  final book = xl.Excel.createExcel();
  book.rename(book.getDefaultSheet()!, 'Attendance Summary');
  for (final entry in report.sheets.entries) {
    final sheet = book[entry.key];
    final grid = entry.value;
    final style = xl.CellStyle(
      bold: true,
      backgroundColorHex: xl.ExcelColor.fromHexString('#DCEBFA'),
    );
    for (final (i, r) in grid.indexed) {
      for (final (j, value) in r.indexed) {
        final cell = sheet.cell(
          xl.CellIndex.indexByColumnRow(columnIndex: j, rowIndex: i),
        );
        if (value != null) {
          cell.value = value is int
              ? xl.IntCellValue(value)
              : value is double
              ? xl.DoubleCellValue(value)
              : xl.TextCellValue(value.toString());
        }
        if (i == 0) {
          cell.cellStyle = style;
          final length = grid
              .map((row) => row[j]?.toString().length ?? 0)
              .fold<int>(12, (a, b) => a > b ? a : b);
          sheet.setColumnWidth(j, (length + 4).clamp(14, 65).toDouble());
        }
      }
    }
    sheet.setAutoFilter(
      xl.CellIndex.indexByString('A1'),
      xl.CellIndex.indexByColumnRow(
        columnIndex: grid.first.length - 1,
        rowIndex: grid.length - 1,
      ),
    );
  }
  return Uint8List.fromList(book.encode()!);
}

Future<pw.Document> _document() async {
  final regular = pw.Font.ttf(await rootBundle.load('assets/Report.ttf'));
  final bold = pw.Font.ttf(await rootBundle.load('assets/ReportBold.ttf'));
  return pw.Document(
    theme: pw.ThemeData.withFont(base: regular, bold: bold),
  );
}

final ink = PdfColor.fromHex('#365777'), sky = PdfColor.fromHex('#DCEBFA');
pw.Widget _brand(pw.ImageProvider logo) => pw.Row(
  children: [
    pw.Image(logo, width: 22, height: 22),
    pw.SizedBox(width: 7),
    pw.Text(
      'attendify.',
      style: pw.TextStyle(
        fontSize: 16,
        fontWeight: pw.FontWeight.bold,
        color: ink,
      ),
    ),
  ],
);
Future<Uint8List> reportPdf(Report r) async {
  final doc = await _document();
  final logo = pw.MemoryImage(
    (await rootBundle.load('assets/brand.png')).buffer.asUint8List(),
  );
  final t = r.totals, info = r.settings;
  final made = stamp(now());
  pw.Widget table(Grid g) => pw.TableHelper.fromTextArray(
    data: g.map((row) => row.map((c) => c?.toString() ?? '').toList()).toList(),
    headerDecoration: pw.BoxDecoration(color: sky),
    headerStyle: pw.TextStyle(
      fontSize: 10,
      fontWeight: pw.FontWeight.bold,
      color: ink,
    ),
    cellStyle: const pw.TextStyle(fontSize: 9),
    cellPadding: const pw.EdgeInsets.all(5),
    border: pw.TableBorder.all(color: sky, width: .5),
    cellAlignment: pw.Alignment.centerLeft,
  );
  doc.addPage(
    pw.MultiPage(
      maxPages: 500,
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(30),
      header: (ctx) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 12),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            _brand(logo),
            pw.Expanded(
              child: pw.Center(
                child: pw.FittedBox(
                  fit: pw.BoxFit.scaleDown,
                  child: pw.Text(info['institution']),
                ),
              ),
            ),
            if ((info['logo'] ?? '') != '')
              pw.Image(pw.MemoryImage(base64Decode(info['logo'])), height: 28),
          ],
        ),
      ),
      footer: (ctx) => pw.Text(
        'Generated $made Â· ${ctx.pageNumber} / ${ctx.pagesCount}',
        style: const pw.TextStyle(fontSize: 9),
      ),
      build: (_) => [
        pw.Text(
          r.type,
          style: pw.TextStyle(fontSize: 19, fontWeight: pw.FontWeight.bold),
        ),
        pw.Text(
          '${info["program"]} Â· Year ${info["year_level"]} Â· ${info["section"]}    |    ${r.period}   |   ${r.denominator}',
        ),
        pw.Text(
          r.subjects
              .where(
                (sub) => r.sessions.any((s) => s['subject_id'] == sub['id']),
              )
              .map(
                (s) =>
                    '${s["name"]} ${s["instructor"]} Â· ${s["academic_year"]} ${s["semester"]}',
              )
              .join('   /   '),
        ),
        pw.SizedBox(height: 10),
        pw.Text(
          'Enrolled in scope  ${r.members.length}     Sessions  ${t.completed}     Present  ${t.present}     Late  ${t.lateCount}     Absent  ${t.absent}     Excused  ${t.excused}     Attendance  ${t.percent(r.include)}',
        ),
        pw.SizedBox(height: 7),
        pw.Row(
          children: [
            for (final (i, n) in [
              t.present,
              t.lateCount,
              t.absent,
              t.excused,
            ].indexed)
              if (n > 0)
                pw.Expanded(
                  flex: n,
                  child: pw.Container(
                    height: 10,
                    color: [
                      ink,
                      PdfColors.amber300,
                      PdfColors.orange300,
                      PdfColors.purple200,
                    ][i],
                  ),
                ),
          ],
        ),
        pw.SizedBox(height: 12),
        table(r.primary),
        if (r.type != 'Complete class') ...[
          pw.SizedBox(height: 14),
          pw.Text('Individual attendance'),
          pw.SizedBox(height: 6),
          table(r.individual),
        ],
      ],
    ),
  );
  return doc.save();
}
