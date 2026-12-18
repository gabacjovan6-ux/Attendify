part of 'main.dart';

const _cameraBridge = MethodChannel('attendify/camera');
bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
const _policy = '2026-12-18.1';

class LaunchFlow extends StatefulWidget {
  final VoidCallback toggle;
  const LaunchFlow({super.key, required this.toggle});
  @override
  State<LaunchFlow> createState() => _LaunchFlowState();
}

enum _Stage { splash, setup, terms, camera, loading, workspace, error }

class _LaunchFlowState extends State<LaunchFlow> {
  var stage = _Stage.splash;
  late Project project;
  String get _noticeVersion => '$_policy|${project.url}';
  bool pressing = false;
  String problem = '';
  @override
  void initState() {
    super.initState();
    unawaited(start());
  }

  void show(_Stage next) {
    if (mounted) {
      setState(() {
        stage = next;
        pressing = false;
      });
    }
  }

  Future<void> start() async {
    try {
      final saved = fixedProject ? null : await readProject();
      if (!mounted) return;
      if (stage == _Stage.splash && !MediaQuery.disableAnimationsOf(context)) {
        await Future<void>.delayed(const Duration(milliseconds: 1250));
      }
      if (!mounted) return;
      if (!fixedProject && saved == null) {
        show(_Stage.setup);
        return;
      }
      project = fixedProject
          ? Project(projectUrl, projectKey)
          : Project.decode(saved!);
      final seen = await readNotice();
      if (seen == null || !seen.startsWith('$_noticeVersion|')) {
        show(_Stage.terms);
        return;
      }
      if (_android && seen.endsWith('|pending')) {
        show(_Stage.camera);
        return;
      }
      await open();
    } catch (e) {
      problem = fixedProject
          ? 'Check the configured Supabase URL and publishable key.'
          : 'Unable to read your settings. Check available storage and try again.';
      show(_Stage.error);
    }
  }

  Future<void> accept() async {
    if (pressing) return;
    setState(() => pressing = true);
    try {
      await writeNotice(
        '$_noticeVersion|${now()}|${_android ? "pending" : "done"}',
      );
      if (_android) {
        show(_Stage.camera);
      } else {
        await open();
      }
    } catch (e) {
      problem =
          'Your choice could not be saved. Allow local storage and try again.';
      show(_Stage.error);
    }
  }

  Future<void> camera(bool request) async {
    if (pressing) return;
    setState(() => pressing = true);
    try {
      final allowed =
          request && await _cameraBridge.invokeMethod<bool>('request') == true;
      if (request && !allowed) {
        say('Camera access is off. You can still use manual attendance.');
      }
    } on PlatformException {
      say('Camera unavailable. You can enable it later in Settings.');
    }
    try {
      final saved = await readNotice();
      if (saved == null) throw 'Missing agreement';
      await writeNotice(saved.replaceFirst(RegExp(r'\|pending$'), '|done'));
      await open();
    } catch (e) {
      problem = 'Could not save camera setup. Please try again.';
      show(_Stage.error);
    }
  }

  Future<void> open() async {
    show(_Stage.loading);
    try {
      // Resolve the home screen's bundled artwork behind the skeleton. A slow
      // Android asset decode should never leave a row of empty action buttons.
      await Future.wait([
        const SvgAssetLoader('assets/books.svg').loadBytes(null),
        for (final icon in {
          ...icons,
          'menu',
          'circle-user',
          'scan-line',
          'calendar-clock',
          'chevron-right',
          'bell',
          'graduation-cap',
          'plus',
        })
          SvgAssetLoader('assets/icons/$icon.svg').loadBytes(null),
      ]);
      final session = DeviceSession(project.ref);
      await Supabase.initialize(
        url: project.url,
        publishableKey: project.key,
        debug: false,
        authOptions: FlutterAuthClientOptions(
          authFlowType: AuthFlowType.pkce,
          localStorage: session,
          pkceAsyncStorage: session,
          detectSessionInUriPredicate: (uri) => oauthCallback(uri, web: kIsWeb),
        ),
      );
      show(_Stage.workspace);
    } catch (e) {
      problem = 'Could not start the shared workspace. Check your connection and project settings.';
      show(_Stage.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    switch (stage) {
      case _Stage.splash:
        return const _Intro();
      case _Stage.setup:
        return ConnectProject(
          onConnect: (value) async {
            await writeProject(value.encode());
            project = value;
            show(_Stage.terms);
          },
        );
      case _Stage.terms:
        return NoticePage(onAgree: pressing ? null : accept, review: false);
      case _Stage.camera:
        return Scaffold(
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(26),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 410),
                  child: stack([
                    Align(alignment: Alignment.centerLeft, child: brand()),
                    const SizedBox(height: 12),
                    Container(
                      height: 168,
                      decoration: BoxDecoration(
                        color: powder,
                        borderRadius: BorderRadius.circular(30),
                      ),
                      child: Center(
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            glyph('scan', size: 122, color: deep),
                            glyph('qr-code', size: 64, color: deep),
                          ],
                        ),
                      ),
                    ),
                    heading('Scan student IDs', 27),
                    const Text(
                      'Allow camera access to mark attendance with a QR code. Camera frames are processed on this device. The app does not save photos or video.',
                      style: TextStyle(fontSize: 16, height: 1.5),
                    ),
                    hint(
                      'You can skip this step and use the class roster for manual entry.',
                    ),
                    action(
                      'Allow camera',
                      'scan-line',
                      pressing ? null : () => camera(true),
                      primary: true,
                    ),
                    TextButton(
                      onPressed: pressing ? null : () => camera(false),
                      child: const Text('Not now'),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        );
      case _Stage.loading:
        return const LoadingHome();
      case _Stage.workspace:
        return Gate(
          toggle: widget.toggle,
          project: project,
          disconnect: fixedProject
              ? null
              : () async {
                  final owner = project.ref;
                  try {
                    await Supabase.instance.client.auth
                        .signOut(scope: SignOutScope.local);
                  } catch (_) {
                    // Ignore network/auth errors and clear local session below.
                  }
                  await DeviceSession(owner).clear();
                  await writeProject(null);
                  await Supabase.instance.dispose();
                  show(_Stage.setup);
                },
        );
      case _Stage.error:
        return Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: stack([
                heading('Couldn’t open attendify.'),
                Text(problem),
                action('Try again', 'refresh-cw', start, primary: true),
                if (!fixedProject)
                  action(
                    'Review project settings',
                    'settings',
                    () => show(_Stage.setup),
                  ),
              ]),
            ),
          ),
        );
    }
  }
}

class _Intro extends StatelessWidget {
  const _Intro();
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: TweenAnimationBuilder<double>(
        duration: Duration(
          milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 1020,
        ),
        tween: Tween(begin: 0, end: 1),
        builder: (_, v, child) {
          final t = Curves.easeOutCubic.transform((v * 1.45).clamp(0.0, 1.0));
          final word = Curves.easeOutCubic.transform(
            ((v - .24) / .65).clamp(0.0, 1.0),
          );
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Transform.scale(
                scale: .72 + .28 * t,
                child: Opacity(
                  opacity: t,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x382b6cfa),
                          blurRadius: 36,
                          offset: Offset(0, 12),
                        ),
                      ],
                    ),
                    child: Image.asset(
                      'assets/brand.png',
                      width: 96,
                      height: 96,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Transform.translate(
                offset: Offset(0, 14 * (1 - word)),
                child: Opacity(
                  opacity: word,
                  child: const Text(
                    'attendify.',
                    style: TextStyle(
                      fontSize: 36,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1.5,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class LoadingHome extends StatelessWidget {
  const LoadingHome({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Semantics(
        label: 'Loading class records',
        liveRegion: true,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 700),
              child: stack([
                Align(alignment: Alignment.centerLeft, child: brand()),
                const SizedBox(height: 7),
                const _Bones(height: 28, fraction: .55),
                const _Bones(height: 15, fraction: .36),
                const _Bones(height: 212),
                for (int i = 0; i < 4; i++) const _Bones(height: 77),
              ]),
            ),
          ),
        ),
      ),
    ),
  );
}

class _Bones extends StatelessWidget {
  final double height, fraction;
  const _Bones({required this.height, this.fraction = 1});
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: FractionallySizedBox(
      widthFactor: fraction,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: Theme.of(context).brightness == Brightness.light
              ? const Color(0xffe3ecf7)
              : deep,
        ),
      ),
    ),
  );
}

class NoticePage extends StatelessWidget {
  final bool review;
  final VoidCallback? onAgree;
  const NoticePage({super.key, this.review = true, this.onAgree});
  @override
  Widget build(BuildContext context) {
    final copy = <String, String>{
      'Who may use the app': 'Use attendify. only to manage attendance you are authorized to handle. Verify the person presenting each card, correct mistakes with a reason and keep accounts and exports private.',
      'What the app records': 'Student names, numbers, email addresses, enrollment, QR references, attendance, dates, corrections, administrator identity, device identifiers and sync activity support class records and reports.',
      'Where records go': 'Shared records go to your configured Supabase project. Android keeps an encrypted offline copy and pending changes. The browser keeps public project settings locally and your login in session storage. Google sign-in shares account identity with Supabase.',
      'Optional absence emails': 'An authorized administrator can send an individual absence notice with the subject and session time to the student’s personal email, or institutional email if no personal address is on file. Verify addresses and sync offline scans before notifications run.',
      'Optional Google Drive copy': 'An administrator can separately authorize a scheduled copy of the class roster, subjects and attendance to a private Google Drive folder. The copy contains student information. Use only an approved account, restrict access and remove old copies according to school policy.',
      'Camera and files': 'Camera access is optional. The scanner reads QR codes on your device. The app does not store camera footage. A card displays the name, ID, and email. Share each card only with its owner. Downloads remain wherever you save them.',
      'Retention and your choices': 'Archiving preserves attendance history. Retention follows the project operator’s policy. Signing out does not erase the encrypted offline cache. Ask your class administrator to review, correct or remove records and explain retention.',
      'Questions and corrections': 'Contact attendify.iq through the channel where you received the app. Tell us which record needs attention without sending your QR code or password.',
    };
    return Scaffold(
      appBar: review
          ? AppBar(
              title: const Text('Terms & privacy'),
              leading: tool(
                'chevron-left',
                'Back',
                () => Navigator.pop(context),
              ),
            )
          : null,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
                    children: [
                      if (!review) ...[
                        Align(alignment: Alignment.centerLeft, child: brand()),
                        const SizedBox(height: 24),
                        heading('Terms & privacy', 28),
                      ],
                      const SizedBox(height: 7),
                      hint('attendify.iq  ·  18 December 2026'),
                      const SizedBox(height: 20),
                      panel(
                        Row(
                          children: [
                            square('shield-check', Colors.white),
                            const SizedBox(width: 12),
                            Expanded(
                              child: const Text(
                                'Only authorized administrators may access shared records.',
                                style: TextStyle(
                                  color: ink,
                                  fontWeight: FontWeight.w600,
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                        color: powder,
                        pad: 14,
                      ),
                      for (final e in copy.entries) ...[
                        const SizedBox(height: 20),
                        heading(e.key, 17),
                        const SizedBox(height: 6),
                        Text(
                          e.value,
                          style: const TextStyle(fontSize: 14, height: 1.52),
                        ),
                      ],
                    ],
                  ),
                ),
                if (!review)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 8, 22, 14),
                    child: stack([
                      hint(
                        'By tapping I agree, you accept the terms and acknowledge this privacy notice. Close the app if you disagree.',
                      ),
                      action('I agree', 'check', onAgree, primary: true),
                    ], gap: 9),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
