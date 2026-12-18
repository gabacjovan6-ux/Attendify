part of 'main.dart';

class ConnectProject extends StatefulWidget {
  final Future<void> Function(Project) onConnect;
  final Future<void> Function(Project)? verify;
  const ConnectProject({super.key, required this.onConnect, this.verify});
  @override
  State<ConnectProject> createState() => _ConnectProjectState();
}

class _ConnectProjectState extends State<ConnectProject> {
  final url = TextEditingController(), keyInput = TextEditingController();
  bool busy = false;
  String error = '';

  @override
  void dispose() {
    url.dispose();
    keyInput.dispose();
    super.dispose();
  }

  Future<void> connect() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final project = Project(url.text, keyInput.text);
      await (widget.verify?.call(project) ?? project.verify());
      if (mounted) await widget.onConnect(project);
    } catch (e) {
      if (mounted) setState(() => error = message(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: panel(
              stack([
                Align(alignment: Alignment.centerLeft, child: brand()),
                const SizedBox(height: 3),
                heading('Connect your workspace', 25),
                hint(
                  'One-time setup on this device. Use the same Supabase project on your phone and computer.',
                ),
                TextField(
                  controller: url,
                  enabled: !busy,
                  autocorrect: false,
                  enableSuggestions: false,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'Project URL',
                    hintText: 'https://your-project.supabase.co',
                  ),
                ),
                TextField(
                  controller: keyInput,
                  enabled: !busy,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: const InputDecoration(
                    labelText: 'Publishable key',
                    hintText: 'sb_publishable_…',
                  ),
                  onSubmitted: (_) => connect(),
                ),
                hint(
                  'Use the public key from Connect in your Supabase dashboard. Never enter a password or secret key here.',
                ),
                if (error.isNotEmpty)
                  Text(
                    error,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                action(
                  busy ? 'Connecting…' : 'Connect workspace',
                  'cloud-upload',
                  busy ? null : connect,
                  primary: true,
                ),
                const Divider(height: 8),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Setting up a new project?'),
                  children: [
                    stack([
                      hint(
                        '1. Create a Supabase project. Open SQL Editor and run the database file once on an empty project.',
                      ),
                      action(
                        'Download database SQL',
                        'file-down',
                        () => guard(() async {
                          final sql = await rootBundle.loadString(
                            'assets/drive/Attendify-database.sql',
                          );
                          await download(
                            'Attendify-database.sql',
                            utf8.encode(sql),
                            'text/plain',
                          );
                        }),
                      ),
                      hint(
                        '2. In Authentication, enable Google or create an administrator with email and password. Assign the verified account with provision-admin.sql.',
                      ),
                      action(
                        'Download admin SQL',
                        'file-down',
                        () => guard(() async {
                          final sql = await rootBundle.loadString(
                            'assets/drive/provision-admin.sql',
                          );
                          await download(
                            'provision-admin.sql',
                            utf8.encode(sql),
                            'text/plain',
                          );
                        }),
                      ),
                      hint(
                        '3. Copy the project URL and publishable key into the fields above.',
                      ),
                      action(
                        'Open Supabase',
                        'circle-user',
                        () => guard(() async {
                          if (!await launchUrl(
                            Uri.parse('https://supabase.com/dashboard'),
                          )) {
                            throw 'Open supabase.com/dashboard in your browser.';
                          }
                        }),
                      ),
                    ]),
                  ],
                ),
              ]),
            ),
          ),
        ),
      ),
    ),
  );
}
