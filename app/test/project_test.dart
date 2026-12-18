import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:attendify/drive.dart';
import 'package:attendify/main.dart';
import 'package:attendify/project.dart';
import 'package:attendify/repository.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const url = 'https://project-one.supabase.co';
  const key = 'sb_publishable_publictest123';
  final project = Project(url, key);
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('only hosted project addresses and public keys are accepted', () {
    final valid = Project('  $url/ ', ' $key ');
    expect(valid.ref, 'project-one');
    expect(Project.decode(valid.encode()).url, url);
    for (final input in [
      'http://project-one.supabase.co',
      '$url/path',
      '$url.other.test',
      '$url@evil.test',
      '$url?query',
      '',
    ]) {
      expect(() => Project(input, key), throwsA(isA<String>()));
    }
    for (final input in [
      'sb_secret_privatekey123456',
      'eyJ.test.key',
      'sb_publishable_',
      '$key\'',
    ]) {
      expect(() => Project(url, input), throwsA(isA<String>()));
    }
  });

  test(
    'workspace verification checks public auth settings before saving',
    () async {
      final requests = <http.Request>[];
      final googleEnabled = await project.verify(
        client: MockClient((request) async {
          requests.add(request);
          return http.Response('{"external":{"google":true}}', 200);
        }),
      );
      expect(googleEnabled, isTrue);
      expect(
        await project.verify(
          client: MockClient(
            (_) async => http.Response(
              '{"external":{"google":false,"email":true}}',
              200,
            ),
          ),
        ),
        isFalse,
      );
      expect(requests.single.url.toString(), '$url/auth/v1/settings');
      expect(requests.single.headers['apikey'], key);
      expect(requests.single.headers['authorization'], isNull);
      expect(requests.single.body, isEmpty);
      for (final code in [200, 401, 403, 500]) {
        await expectLater(
          project.verify(
            client: MockClient((_) async => http.Response('{}', code)),
          ),
          throwsA(isA<String>()),
        );
      }
    },
  );

  test('Gmail handle and registered email select the same login', () {
    expect(loginEmail('  Admin.User  '), 'admin.user@gmail.com');
    expect(loginEmail('Admin.User@Gmail.com'), 'admin.user@gmail.com');
    expect(loginEmail('Staff@School.edu.ph'), 'staff@school.edu.ph');
    for (final name in ['', 'a@b@c.com', 'user name', '...']) {
      expect(() => loginEmail(name), throwsA(isA<String>()));
    }
  });

  test('Google redirects require the exact callback for this platform', () {
    bool android(String value) => oauthCallback(Uri.parse(value), web: false);
    bool web(String value) => oauthCallback(
      Uri.parse(value),
      web: true,
      base: Uri.parse('https://school.example/app/'),
    );
    expect(android('$androidCallback?code=abc'), isTrue);
    expect(android('$androidCallback?error=denied'), isTrue);
    expect(android(androidCallback), isFalse);
    expect(android('$androidCallback/other?code=abc'), isFalse);
    expect(
      android('org.attendify.attendify://other/callback?code=abc'),
      isFalse,
    );
    expect(web('https://school.example/app/?code=123'), isTrue);
    expect(web('https://other.example/app/?code=123'), isFalse);
    expect(web('https://school.example/other/?code=123'), isFalse);
    expect(web('https://school.example/app/'), isFalse);
  });

  test('sessions and PKCE storage are isolated per project', () async {
    const first = DeviceSession('one'), other = DeviceSession('two');
    await first.persistSession('first-session');
    await first.setItem(key: 'pkce', value: 'proof');
    expect(await first.hasAccessToken(), isTrue);
    expect(await other.accessToken(), isNull);
    expect(await other.getItem(key: 'pkce'), isNull);
    expect(await first.getItem(key: 'pkce'), 'proof');
    await first.removeItem(key: 'pkce');
    await first.removePersistedSession();
    expect(await first.hasAccessToken(), isFalse);
    expect(await first.getItem(key: 'pkce'), isNull);
  });

  testWidgets(
    'a clean installation offers workspace setup and rejects secrets',
    (tester) async {
      await tester.pumpWidget(const Attendify());
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('Connect your workspace'), findsOneWidget);
      expect(find.byType(Workspace), findsNothing);
      await tester.enterText(find.byType(TextField).first, url);
      await tester.enterText(
        find.byType(TextField).last,
        'sb_secret_never-use',
      );
      await tester.ensureVisible(find.text('Connect workspace'));
      await tester.tap(find.text('Connect workspace'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Only the public'), findsOneWidget);
      expect(find.byType(Workspace), findsNothing);
      await tester.ensureVisible(find.text('Setting up a new project?'));
      await tester.tap(find.text('Setting up a new project?'));
      await tester.pumpAndSettle();
      expect(find.text('Download database SQL'), findsOneWidget);
      expect(find.text('Download admin SQL'), findsOneWidget);
    },
  );

  testWidgets('a verified connection is the only route out of setup', (
    tester,
  ) async {
    Project? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: ConnectProject(
          onConnect: (p) async {
            saved = p;
          },
          verify: (p) async {
            expect(p.ref, project.ref);
          },
        ),
      ),
    );
    await tester.enterText(find.byType(TextField).first, url);
    await tester.enterText(find.byType(TextField).last, key);
    await tester.tap(find.text('Connect workspace'));
    await tester.pumpAndSettle();
    expect(saved?.encode(), project.encode());
  });

  testWidgets(
    'admin login submits the registered Gmail address to Supabase and rejects an unassigned user',
    (tester) async {
      final paths = <String>[];
      var assigned = false;
      final client = MockClient((request) async {
        paths.add(request.url.path);
        if (request.url.path == '/auth/v1/token') {
          final body = jsonDecode(request.body);
          expect(body['email'], 'class.admin@gmail.com');
          expect(body['password'], 'test-only');
          return http.Response(
            jsonEncode({
              'access_token': 'e30.eyJleHAiOjQxMDI0NDQ4MDB9.bW9jaw',
              'refresh_token': 'refresh',
              'expires_in': 3600,
              'token_type': 'bearer',
              'user': {
                'id': 'user-id',
                'aud': 'authenticated',
                'email': body['email'],
                'app_metadata': {},
                'user_metadata': {},
                'created_at': '2026-01-01T00:00:00Z',
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/rest/v1/rpc/attendify_classes') {
          return http.Response(
            assigned
                ? '[{"id":"class1","title":"Class A"},{"id":"class2","title":"Class B"}]'
                : '[]',
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 400);
      });
      const session = DeviceSession('project-one');
      await tester.runAsync(
        () => Supabase.initialize(
          url: url,
          publishableKey: key,
          debug: false,
          httpClient: client,
          authOptions: const FlutterAuthClientOptions(
            detectSessionInUri: false,
            autoRefreshToken: false,
            localStorage: session,
            pkceAsyncStorage: session,
          ),
        ),
      );
      try {
        await tester.pumpWidget(
          MaterialApp(
            home: Gate(
              project: project,
              toggle: () {},
              googleProvider: Future.value(false),
            ),
          ),
        );
        await tester.pumpAndSettle(
          const Duration(milliseconds: 100),
          EnginePhase.sendSemanticsUpdate,
          const Duration(seconds: 3),
        );
        expect(find.text('Continue with Google'), findsNothing);
        expect(find.text('Sign in with password'), findsOneWidget);
        await tester.tap(find.byTooltip('Show password'));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Hide password'), findsOneWidget);
        await tester.pumpWidget(
          MaterialApp(
            home: Gate(
              key: const ValueKey('google'),
              project: project,
              toggle: () {},
              googleProvider: Future.value(true),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Continue with Google'), findsOneWidget);
        await tester.enterText(find.byType(TextField).first, 'Class.Admin');
        await tester.enterText(find.byType(TextField).last, 'test-only');
        await tester.ensureVisible(find.text('Sign in with password'));
        await tester.tap(find.text('Sign in with password'));
        await tester.pumpAndSettle(
          const Duration(milliseconds: 100),
          EnginePhase.sendSemanticsUpdate,
          const Duration(seconds: 3),
        );
        expect(paths, ['/auth/v1/token', '/rest/v1/rpc/attendify_classes']);
        expect(
          find.textContaining('no assigned class'),
          findsOneWidget,
          reason: tester
              .widgetList<Text>(find.byType(Text))
              .map((w) => w.data)
              .join(' '),
        );
        expect(find.byType(Workspace), findsNothing);
        assigned = true;
        await tester.tap(find.text('Refresh classes'));
        await tester.pumpAndSettle();
        expect(find.text('Class A'), findsOneWidget);
        expect(find.text('Class B'), findsOneWidget);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.runAsync(
          () => Supabase.instance.dispose().timeout(const Duration(seconds: 3)),
        );
        client.close();
      }
    },
  );

  test('Drive setup is scoped to one account and class with no session credentials', () async {
    const id = '00000000-0000-4000-8000-000000000001';
    const admin = '00000000-0000-4000-8000-000000000002';
    await expectLater(
      driveSetup(project, 'invalid', admin),
      throwsA(isA<String>()),
    );
    final zip = ZipDecoder().decodeBytes(await driveSetup(project, id, admin));
    expect(zip.length, 3);
    String read(String name) => utf8.decode(zip.findFile(name)!.content);
    final code = read('Code.gs');
    for (final value in [
      url,
      key,
      id,
      admin,
      'everyMinutes(15)',
      '/auth/v1/logout?scope=local',
    ]) {
      expect(code, contains(value));
    }
    expect(code, isNot(contains('__ADMIN_ID__')));
    expect(code, isNot(contains('sb_secret_')));
    final manifest = jsonDecode(read('appsscript.json'));
    expect(
      manifest['oauthScopes'],
      contains('https://www.googleapis.com/auth/drive.file'),
    );
    expect(
      manifest['oauthScopes'],
      isNot(contains('https://www.googleapis.com/auth/drive')),
    );
  });

  test('embedded SQL downloads match migration sources and admin template', () {
    String clean(String text) => text.replaceAll('\r\n', '\n').trim();
    final migrations =
        Directory('../supabase/migrations')
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('.sql'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    final expected = migrations
        .map(
          (f) =>
              '-- ${f.uri.pathSegments.last}\n${clean(f.readAsStringSync())}',
        )
        .join('\n\n');
    expect(
      clean(File('assets/drive/Attendify-database.sql').readAsStringSync()) ==
          expected,
      isTrue,
    );
    expect(
      clean(File('assets/drive/provision-admin.sql').readAsStringSync()) ==
          clean(File('../supabase/provision-admin.sql').readAsStringSync()),
      isTrue,
    );
  });
}
