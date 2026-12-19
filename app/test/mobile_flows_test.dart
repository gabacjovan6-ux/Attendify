import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:attendify/domain.dart';
import 'package:attendify/exports.dart';
import 'package:attendify/main.dart';
import 'package:attendify/repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class _DemoBook extends Book {
  _DemoBook()
    : super('demo', save: (_, _) async {}, read: (_) async => null);
  final requests = <List<String>>[];

  @override
  Future<RowData> cards(List<String> ids) {
    requests.add(ids);
    return super.cards(ids);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _DemoBook b;
  setUp(() async {
    b = _DemoBook();
    await b.start(polling: false);
  });
  tearDown(() => b.dispose());
  Future<void> phone(WidgetTester tester, {Widget? child}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        scaffoldMessengerKey: messenger,
        home: child ?? Workspace(book: b, toggle: () {}),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    final w = find.text(label).last;
    await tester.ensureVisible(w);
    await tester.pumpAndSettle();
    await tester.tap(w);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'registered account is required before camera setup and after a restart',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      await phone(tester, child: LaunchFlow(toggle: () {}));
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(
        find.text('Terms & privacy'),
        findsOneWidget,
        reason: tester
            .widgetList<Text>(find.byType(Text))
            .map((w) => w.data)
            .join(' | '),
      );
      expect(find.text('Sign in'), findsNothing);
      expect(find.text('Allow camera'), findsNothing);
      await tap(tester, 'I agree');
      expect(find.text('Welcome back'), findsOneWidget);
      expect(find.text('Not now'), findsNothing);

      await tester.enterText(find.byType(TextField).first, 'jovangabac2026');
      await tester.enterText(find.byType(TextField).last, 'not-the-password');
      await tap(tester, 'Sign in');
      expect(find.text('Incorrect username or password.'), findsOneWidget);
      expect(find.text('Not now'), findsNothing);

      await tester.enterText(find.byType(TextField).first, 'someone-else');
      await tester.enterText(find.byType(TextField).last, 'jovangabac@2026');
      await tap(tester, 'Sign in');
      expect(find.text('Incorrect username or password.'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'jovangabac2026');
      await tester.enterText(find.byType(TextField).last, 'jovangabac@2026');
      await tap(tester, 'Sign in');
      expect(find.text('Not now'), findsOneWidget);
      expect(find.text('Sign in'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(MaterialApp(home: LaunchFlow(toggle: () {})));
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('Allow camera'), findsNothing);
      expect(find.text('I agree'), findsNothing);
      expect(find.text('Welcome back'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'jovangabac2026');
      await tester.enterText(find.byType(TextField).last, 'jovangabac@2026');
      await tap(tester, 'Sign in');
      expect(find.text('Allow camera'), findsOneWidget);
    },
  );
  testWidgets('admin can choose the late cutoff on a phone', (tester) async {
    // Keep the book's serialized write queue in the widget test clock.
    b.dispose();
    b = _DemoBook();
    await b.start(polling: false);
    await phone(tester);
    await tap(tester, 'New session');
    final cutoff = find.textContaining('Late from').first;
    await tester.ensureVisible(cutoff);
    await tester.pumpAndSettle();
    await tester.tap(cutoff);
    await tester.pumpAndSettle();
    expect(find.byType(TimePickerDialog), findsOneWidget);
    await tap(tester, 'OK');
    await tap(tester, 'Mark late arrivals');
    expect(find.textContaining('Late from'), findsNothing);
    await tap(tester, 'Mark late arrivals');
    await tap(tester, 'Create session');
    final m = b.meetings.first;
    expect(
      m['timed'],
      true,
      reason: tester
          .widgetList<Text>(find.byType(Text))
          .map((w) => w.data)
          .join(' '),
    );
    expect(
      DateTime.parse(m['late_at'])
          .difference(DateTime.parse(m['start_at']))
          .inMinutes,
      15,
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets('individual report search, filter reset and download menu', (
    tester,
  ) async {
    await phone(tester);
    await tap(tester, 'Reports');
    await tap(tester, 'Subject summary');
    await tap(tester, 'Individual student');
    expect(find.text('Download report'), findsNothing);
    await tap(tester, 'Choose a student');
    await tester.enterText(find.byType(TextField).last, '26-1025');
    await tester.pumpAndSettle();
    await tap(tester, 'Kai Domingo · 26-1025');
    await tap(tester, 'Download report');
    for (final fmt in ['CSV', 'PDF', 'XLSX']) {
      expect(find.text(fmt), findsOneWidget);
    }
    Navigator.pop(tester.element(find.text('CSV')));
    await tester.pumpAndSettle();
    await tap(tester, 'Reset');
    expect(find.text('Choose a student'), findsOneWidget);
    await tap(tester, 'Individual student');
    await tap(tester, 'Monthly attendance');
    expect(find.text('Choose a month'), findsOneWidget);
    expect(find.text('Choose a student'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('select and clear filtered student cards on a phone', (
    tester,
  ) async {
    await phone(tester);
    await tap(tester, 'ID cards');
    await tap(tester, 'Multiple students');
    await tester.enterText(find.byType(TextField).last, 'Kai Domingo');
    await tester.pumpAndSettle();
    await tap(tester, 'Select visible (1)');
    expect(find.text('1 of 36 selected'), findsOneWidget);
    await tap(tester, 'All active');
    expect(find.text('36 of 36 selected'), findsOneWidget);
    await tap(tester, 'Clear');
    expect(find.text('0 of 36 selected'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'cancelling a batch never requests codes and a stale confirmation stops',
    (tester) async {
      await phone(tester);
      await tap(tester, 'ID cards');
      await tap(tester, 'Multiple students');
      b.requests.clear();
      await tap(tester, 'All active');
      await tap(tester, 'PNG ZIP');
      expect(find.text('Export 36 student IDs?'), findsOneWidget);
      await tap(tester, 'Cancel');
      expect(b.requests, isEmpty);

      await tap(tester, 'JPG ZIP');
      await tester.runAsync(
        () => b.act('revoke', {'id': b.people.first['id']}),
      );
      await tester.pumpAndSettle();
      await tap(tester, 'Export');
      expect(find.textContaining('Review the selection'), findsOneWidget);
      expect(b.requests, isEmpty);
      await tap(tester, 'Print A4 PDF');
      expect(find.text('Export 35 student IDs?'), findsOneWidget);
      await tap(tester, 'Cancel');
    },
  );
  test(
    'card checks allow normal refreshes but reject stale or inactive IDs',
    () async {
      final student = b.people.first;
      final original = [student];
      final code = student['sampleProof'] as String;
      checkCardSelection(original, [clone(student)]);
      for (final changed in [
        {'name': 'Renamed Example'},
        {'program': 'BSCS'},
        {'year_level': '4'},
        {'section': 'C'},
        {'number': '26-0001'},
        {'digest': 'rotated'},
      ]) {
        expect(
          () => checkCardSelection(original, [
            {...student, ...changed},
          ]),
          throwsA(contains('changed')),
        );
      }
      for (final changed in [
        {'archived': true},
        {'expires': '2020-01-01T00:00:00Z'},
        {'digest': null},
      ]) {
        final inactive = {...student, ...changed};
        expect(
          () => checkCardSelection(original, [inactive]),
          throwsA(contains('changed')),
        );
        await expectLater(
          cardImage(inactive, code, false),
          throwsA(contains('changed')),
        );
      }
    },
  );
  test(
    'selected ID files preserve student numbers and reject swapped credentials',
    () async {
      final group = b.people.take(2).toList();
      final codes = await b.cards(group.map<String>((p) => p['id']).toList());
      final zip = ZipDecoder().decodeBytes(await cardZip(group, codes));
      expect(zip.files.map((v) => v.name), [
        'Attendify_26-1001.png',
        'Attendify_26-1002.png',
      ]);
      await expectLater(
        cardImage(group.first, codes[group.last['id']], false),
        throwsA(contains('changed')),
      );
      final card = await cardsPdf([group.first], codes);
      final body = latin1.decode(card);
      expect(body, contains('/FontFile2'));
      final dimensions = RegExp(
        r'/MediaBox\s*\[\s*0(\.0+)?\s+0(\.0+)?\s+([\d.]+)\s+([\d.]+)',
      ).firstMatch(body)!;
      expect(double.parse(dimensions[3]!) * 25.4 / 72, closeTo(53.98, .005));
      expect(double.parse(dimensions[4]!) * 25.4 / 72, closeTo(85.60, .005));
      final long = {
        ...group.first,
        'name': 'A very long name with many components ' * 3,
      };
      expect(
        await cardImage(long, codes[group.first['id']], false),
        isNotEmpty,
      );
    },
  );
}
