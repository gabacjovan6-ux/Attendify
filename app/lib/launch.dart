part of 'main.dart';

const _cameraBridge = MethodChannel('attendify/camera');
bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
const _policy = '2026-12-18.2';
const _owner = 'local';

// Registered local account. The password is compared as a salted SHA-256
// digest so the plain text is not kept in the compiled app. Nothing leaves the
// device: this is a local gate, not a cloud account.
const _account = 'jovangabac2026';
const _salt = 'attendify.login.v1';
const _digest = '4a9c5e53e0ad200c3ed99cde772208c103603e4db8da8f69f15eafaa4538a974';

class LaunchFlow extends StatefulWidget {
  final VoidCallback toggle;
  const LaunchFlow({super.key, required this.toggle});
  @override
  State<LaunchFlow> createState() => _LaunchFlowState();
}

enum _Stage { splash, terms, login, camera, loading, workspace, error }

class _LaunchFlowState extends State<LaunchFlow> {
  var stage = _Stage.splash;
  bool pressing = false;
  String problem = '';
  String loginProblem = '';
  bool hidePassword = true;
  final account = TextEditingController();
  final password = TextEditingController();
  Book? book;
  @override
  void initState() {
    super.initState();
    unawaited(start());
  }

  @override
  void dispose() {
    account.dispose();
    password.dispose();
    book?.dispose();
    super.dispose();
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
      // Read storage first: an async gap keeps inherited-widget lookups out of
      // initState, where MediaQuery is not available yet.
      final seen = await readNotice();
      if (!mounted) return;
      if (stage == _Stage.splash && !MediaQuery.disableAnimationsOf(context)) {
        await Future<void>.delayed(const Duration(milliseconds: 1250));
      }
      if (!mounted) return;
      if (seen == null || !seen.startsWith('$_policy|')) {
        show(_Stage.terms);
        return;
      }
      show(_Stage.login);
    } catch (e) {
      problem =
          'Unable to read local settings. Check available storage and try again.';
      show(_Stage.error);
    }
  }

  Future<void> accept() async {
    if (pressing) return;
    setState(() => pressing = true);
    try {
      await writeNotice('$_policy|${now()}|${_android ? "pending" : "done"}');
      show(_Stage.login);
    } catch (e) {
      problem =
          'Your choice could not be saved. Allow local storage and try again.';
      show(_Stage.error);
    }
  }

  Future<void> signIn() async {
    if (pressing) return;
    final name = account.text.trim();
    final secret = password.text;
    if (name.isEmpty || secret.isEmpty) {
      setState(
        () => loginProblem = 'Enter your username and password to continue.',
      );
      return;
    }
    if (name != _account || digest('$_salt$secret') != _digest) {
      setState(() => loginProblem = 'Incorrect username or password.');
      return;
    }
    setState(() {
      pressing = true;
      loginProblem = '';
    });
    password.clear();
    try {
      final seen = await readNotice();
      if (!mounted) return;
      if (seen != null && !seen.startsWith('$_policy|')) {
        show(_Stage.terms);
      } else if (_android && seen != null && seen.endsWith('|pending')) {
        show(_Stage.camera);
      } else {
        await open();
      }
    } catch (e) {
      problem =
          'Unable to read local settings. Check available storage and try again.';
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
      final b = Book(_owner);
      await b.start(polling: false);
      if (!mounted) {
        b.dispose();
        return;
      }
      book = b;
      show(_Stage.workspace);
    } catch (e) {
      problem =
          'Could not open local records. Check available storage and try again.';
      show(_Stage.error);
    }
  }

  Widget loginPage() => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(26),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 410),
            child: AutofillGroup(
              child: stack([
                Align(alignment: Alignment.centerLeft, child: brand()),
                const SizedBox(height: 8),
                Container(
                  height: 150,
                  decoration: BoxDecoration(
                    color: powder,
                    borderRadius: BorderRadius.circular(30),
                  ),
                  child: Center(
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        glyph('lock-keyhole', size: 94, color: deep),
                        Positioned(
                          right: 86,
                          top: 24,
                          child: glyph('circle-user', size: 44, color: deep),
                        ),
                      ],
                    ),
                  ),
                ),
                heading('Welcome back', 27),
                const Text(
                  'Sign in with the registered class account to open the attendance records saved on this device.',
                  style: TextStyle(fontSize: 16, height: 1.5),
                ),
                TextField(
                  controller: account,
                  autocorrect: false,
                  enableSuggestions: false,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.username],
                  onSubmitted: (_) => FocusScope.of(context).nextFocus(),
                  decoration: InputDecoration(
                    labelText: 'Username',
                    prefixIcon: Padding(
                      padding: const EdgeInsets.all(12),
                      child: glyph('circle-user'),
                    ),
                  ),
                ),
                TextField(
                  controller: password,
                  obscureText: hidePassword,
                  autocorrect: false,
                  enableSuggestions: false,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.password],
                  onSubmitted: (_) => signIn(),
                  decoration: InputDecoration(
                    labelText: 'Password',
                    prefixIcon: Padding(
                      padding: const EdgeInsets.all(12),
                      child: glyph('lock-keyhole'),
                    ),
                    suffixIcon: IconButton(
                      tooltip: hidePassword ? 'Show password' : 'Hide password',
                      onPressed: () =>
                          setState(() => hidePassword = !hidePassword),
                      icon: glyph('eye'),
                    ),
                  ),
                ),
                if (loginProblem.isNotEmpty)
                  Row(
                    children: [
                      glyph(
                        'circle-alert',
                        size: 18,
                        color: const Color(0xffb3261e),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          loginProblem,
                          style: const TextStyle(
                            color: Color(0xffb3261e),
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                action(
                  'Sign in',
                  'arrow-up-right',
                  pressing ? null : signIn,
                  primary: true,
                ),
                hint(
                  'The account is checked on this device only. Ask the class administrator if you need the password reset.',
                ),
              ]),
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    switch (stage) {
      case _Stage.splash:
        return const _Intro();
      case _Stage.terms:
        return NoticePage(onAgree: pressing ? null : accept, review: false);
      case _Stage.login:
        return loginPage();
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
        return Workspace(book: book!, toggle: widget.toggle);
      case _Stage.error:
        return Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: stack([
                heading('Couldn’t open attendify.'),
                Text(problem),
                action('Try again', 'refresh-cw', start, primary: true),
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
      'Who may use the app': 'Use attendify. only to manage attendance you are authorized to handle. Sign in with the registered class account and keep its password private. Verify the person presenting each card, correct mistakes with a reason and keep exports private.',
      'What the app records': 'Student names, student IDs or numbers, program, year level, section, enrollment, QR references, attendance, dates and corrections support class records and reports. No email addresses or other personal contact details are collected.',
      'Where records go': 'Records stay on this device only. Android keeps them in the app’s private encrypted storage; the web build keeps them in this browser’s local storage. The class sign-in is checked on this device too. There is no cloud account, cloud database or automatic upload.',
      'Camera and files': 'Camera access is optional. The scanner reads QR codes on your device. The app does not store camera footage. A card displays the name, ID, program, year level and section. Share each card only with its owner. Downloads remain wherever you save them.',
      'Retention and your choices': 'Archiving preserves attendance history. Removing the app or browser data removes the records. Use the encrypted backup in Settings to keep a portable copy, and keep its password separate.',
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
                                'Records stay on this device. Share cards and reports only with their owners.',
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
