part of 'main.dart';

class Workspace extends StatefulWidget {
  final Book book;
  final Project? project;
  final bool googleEnabled;
  final VoidCallback toggle, logout;
  const Workspace({
    super.key,
    required this.book,
    this.project,
    this.googleEnabled = false,
    required this.toggle,
    required this.logout,
  });
  @override
  State<Workspace> createState() => _Desk();
}

class _Desk extends State<Workspace> {
  Book get b => widget.book;
  int index = 0;
  String? meetingId, qrStudent, profileId;
  String term = '',
      program = '',
      level = '',
      section = '',
      rosterFilter = '',
      subFilter = '',
      personFilter = '',
      yearFilter = '',
      semesterFilter = '',
      monthFilter = '',
      meetingFilter = '';
  bool archived = false,
      include = false,
      bulkCards = false,
      moreFilters = false,
      reportBusy = false;
  String reportType = reportKinds.first;
  DateTimeRange? range;
  final scroll = ScrollController();
  void update(VoidCallback f) {
    if (mounted) setState(f);
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  void go(int page, {String? meeting, String? student}) {
    update(() {
      if (page != index && (page == 6 || page == 5)) {
        clearReportFilters();
      }
      index = page;
      bulkCards = false;
      meetingId = meeting;
      profileId = null;
      rosterFilter = '';
      archived = false;
      term = '';
      program = '';
      level = '';
      section = '';
      if (student != null) qrStudent = student;
    });
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  Future<bool> confirm(
    String title,
    String text, {
    String ok = 'Confirm',
  }) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(ok),
            ),
          ],
        ),
      ) ??
      false;
  Future<RowData?> form(
    String title,
    List<String> fields, {
    RowData? initial,
    String submit = 'Save',
    String? help,
    Map<String, String>? custom,
  }) async {
    final controllers = {
      for (final f in fields)
        f: TextEditingController(text: initial?[f]?.toString() ?? ''),
    };
    final formKey = GlobalKey<FormState>();
    final res = await showDialog<RowData>(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: SizedBox(
          width: 430,
          child: Form(
            key: formKey,
            child: stack([
              if (help != null) hint(help),
              for (final f in fields)
                TextFormField(
                  controller: controllers[f],
                  autofocus: fields.first == f,
                  obscureText: f == 'password' || f == 'confirm_password',
                  maxLines: f == 'reason' ? 3 : 1,
                  decoration: InputDecoration(
                    labelText:
                        custom?[f] ??
                        labels[f] ??
                        (f == 'reason' ? 'Reason' : 'Backup password'),
                  ),
                  validator: (s) =>
                      !['personal', 'instructor'].contains(f) &&
                          s!.trim().isEmpty
                      ? 'Required'
                      : null,
                ),
            ]),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(c, <String, dynamic>{
                  for (final f in fields) f: controllers[f]!.text.trim(),
                });
              }
            },
            child: Text(submit),
          ),
        ],
      ),
    );
    return res;
  }

  Widget nav(int i) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: ListTile(
      selected: i == index,
      selectedTileColor: powder,
      selectedColor: deep,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 13),
      leading: glyph(icons[i], color: i == index ? deep : null),
      title: Text(
        names[i],
        style: TextStyle(
          fontSize: 14,
          fontWeight: i == index ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
      onTap: () => go(i),
    ),
  );
  Widget rail() => SizedBox(
    width: 236,
    child: ListView(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 22),
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 10, bottom: 36),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: brand(),
          ),
        ),
        const Padding(
          padding: EdgeInsets.only(left: 12, bottom: 8),
          child: Text(
            'WORKSPACE',
            style: TextStyle(fontSize: 12, letterSpacing: 1.2),
          ),
        ),
        for (int i = 0; i < 5; i++) nav(i),
        const SizedBox(height: 22),
        const Padding(
          padding: EdgeInsets.only(left: 12, bottom: 8),
          child: Text(
            'INSIGHTS',
            style: TextStyle(fontSize: 12, letterSpacing: 1.2),
          ),
        ),
        nav(5),
        nav(6),
        const SizedBox(height: 34),
        nav(7),
        nav(8),
        nav(9),
        const SizedBox(height: 12),
        panel(
          hint(
            b.demo
                ? 'Fictional class · Changes are saved on this device. Use sample data only.'
                : '${b.queue.length} pending\nLast sync · ${stamp(b.box["last"])}',
          ),
          pad: 14,
        ),
      ],
    ),
  );
  Widget bar(bool mobile) => mobile
      ? phoneHeader()
      : Container(
          color: Theme.of(context).colorScheme.surface,
          padding: EdgeInsets.symmetric(
            horizontal: mobile ? 12 : 30,
            vertical: 12,
          ),
          child: Row(
            children: [
              if (mobile)
                Expanded(
                  child: FittedBox(
                    alignment: Alignment.centerLeft,
                    fit: BoxFit.scaleDown,
                    child: brand(),
                  ),
                )
              else
                Expanded(
                  child: Row(
                    children: [
                      glyph('graduation-cap'),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '${b.settings["program"]} ${b.settings["year_level"]}-${b.settings["section"]}    ·    ${b.settings["semester"]}   ${b.settings["academic_year"]}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              InkWell(
                onTap: () => go(8),
                child: chip(
                  b.demo
                      ? 'Demo'
                      : b.conflict
                      ? 'Review'
                      : b.queue.isNotEmpty
                      ? '${b.queue.length} pending'
                      : b.online
                      ? 'Online'
                      : 'Offline',
                  b.demo
                      ? butter
                      : b.online && !b.conflict
                      ? green
                      : peach,
                ),
              ),
              if (mobile)
                PopupMenuButton<int>(
                  icon: glyph('menu'),
                  tooltip: 'All pages',
                  onSelected: (i) => go(i),
                  itemBuilder: (_) => [
                    for (int i = 0; i < names.length; i++)
                      PopupMenuItem(value: i, child: Text(names[i])),
                  ],
                )
              else ...[
                tool('bell', 'Recent activity', () => go(9)),
                const VerticalDivider(),
                const SizedBox(width: 10),
              ],
              tool('circle-user', 'Administrator settings', () => go(7)),
              if (!mobile)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 180),
                  child: Text(
                    b.settings['profile'],
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
            ],
          ),
        );
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: b,
    builder: (_, child) {
      if (b.locked) {
        return Scaffold(
          body: Center(
            child: panel(
              stack([
                heading('Access revoked'),
                hint('Class data is locked. Contact your administrator.'),
                action('Sign out', 'log-out', widget.logout),
              ]),
            ),
          ),
        );
      }
      final mobile = MediaQuery.sizeOf(context).width < 900;
      final page = switch (index) {
        0 => dashboard(),
        1 => studentsPage(),
        2 => subjectsPage(),
        3 => sessionsPage(),
        4 => cardsPage(),
        5 || 6 => reportPage(),
        7 => settingsPage(),
        8 => syncPage(),
        _ => activityPage(),
      };
      return PopScope(
        canPop: index == 0,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop) {
            if (profileId != null) {
              update(() => profileId = null);
            } else if (meetingId != null) {
              go(3);
            } else {
              go(0);
            }
          }
        },
        child: Scaffold(
          body: SafeArea(
            child: Row(
              children: [
                if (!mobile)
                  Material(
                    color: Theme.of(context).colorScheme.surface,
                    child: rail(),
                  ),
                Expanded(
                  child: Column(
                    children: [
                      bar(mobile),
                      const Divider(height: 1),
                      if (!b.demo && !b.online && !b.stale && !b.conflict)
                        Material(
                          color: powder,
                          child: InkWell(
                            onTap: () => go(8),
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Row(
                                children: [
                                  glyph('wifi-off', size: 17, color: deep),
                                  const SizedBox(width: 8),
                                  const Expanded(
                                    child: Text(
                                      'Offline · New students and subjects appear after sync.',
                                      style: TextStyle(
                                        color: deep,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      if (b.stale || b.conflict)
                        Container(
                          color: butter,
                          padding: const EdgeInsets.all(9),
                          child: Text(
                            b.conflict
                                ? 'Sync needs review. Open Synchronization.'
                                : 'Roster is over a day old. Refresh before scanning.',
                            style: const TextStyle(color: ink),
                          ),
                        ),
                      Expanded(
                        child: SingleChildScrollView(
                          controller: scroll,
                          padding: mobile
                              ? const EdgeInsets.fromLTRB(17, 18, 17, 26)
                              : const EdgeInsets.all(30),
                          child: Align(
                            alignment: Alignment.topCenter,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1420),
                              child: page,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          bottomNavigationBar: mobile ? phoneNavigation() : null,
        ),
      );
    },
  );
  Widget title(String text, String desc, List<Widget> controls) =>
      LayoutBuilder(
        builder: (_, size) {
          final label = stack([
            heading(text, 27),
            if (desc.isNotEmpty) hint(desc),
          ], gap: 4);
          return size.maxWidth < 660 || controls.length > 2
              ? stack([label, if (controls.isNotEmpty) flow(controls)])
              : Row(
                  children: [
                    Expanded(child: label),
                    flow(controls),
                  ],
                );
        },
      );
  Widget stat(String label, int n, String icon, int color, int page) => InkWell(
    onTap: () => go(page),
    child: panel(
      Row(
        children: [
          square(icon, tones[color]),
          const SizedBox(width: 11),
          Expanded(child: stack([hint(label), heading('$n', 24)], gap: 2)),
        ],
      ),
      pad: 14,
    ),
  );
  Widget dashboard() {
    final list = b.meetings.where((s) => s['day'] == today()).toList()
      ..sort((a, z) => a['start_at'].compareTo(z['start_at']));
    final live = list.where((s) => s['status'] == 'Open').firstOrNull;
    final n = tally(list, live: true);
    if (MediaQuery.sizeOf(context).width < 900) return phoneHome(list, live);
    final stats = [
      stat(
        'Total students',
        b.people.where((e) => !e['archived']).length,
        'users',
        0,
        1,
      ),
      stat(
        'Active subjects',
        b.subjects.where((e) => !e['archived']).length,
        'book-open',
        1,
        2,
      ),
      stat('Attended today', n.attended, 'circle-check', 2, 3),
      stat('Absent today', n.absent, 'circle-x', 3, 3),
    ];
    final totals = live == null ? null : tally([live], live: true);
    final feature = panel(
      DefaultTextStyle.merge(
        style: const TextStyle(color: ink),
        child: LayoutBuilder(
          builder: (_, size) => Stack(
            alignment: Alignment.centerRight,
            children: [
              if (size.maxWidth > 280)
                Align(
                  alignment: Alignment.centerRight,
                  child: SvgPicture.asset(
                    'assets/books.svg',
                    width: size.maxWidth * .38,
                  ),
                ),
              stack([
                flow([
                  chip(
                    live == null ? 'Attendance' : 'Live session',
                    live == null ? Colors.white : green,
                  ),
                  if (live != null) hint(b.subject(live['subject_id'])['code']),
                ]),
                Align(
                  alignment: Alignment.centerLeft,
                  child: SizedBox(
                    width: size.maxWidth * .65,
                    child: heading(
                      live == null
                          ? 'Ready for class?'
                          : b.subject(live['subject_id'])['name'],
                      22,
                    ),
                  ),
                ),
                if (live != null) ...[
                  hint('${clock(live["start_at"])} – ${clock(live["end_at"])}'),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: SizedBox(
                      width: size.maxWidth * .59,
                      child: stack([
                        hint(
                          '${totals!.attended} of ${totals.total} attended · ${totals.waiting} left',
                        ),
                        LinearProgressIndicator(
                          value: totals.total == 0
                              ? 0
                              : totals.attended / totals.total,
                          color: deep,
                          backgroundColor: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          minHeight: 7,
                        ),
                      ], gap: 7),
                    ),
                  ),
                  flow([
                    action(
                      'Scan QR code',
                      'scan-line',
                      () => scanner(live),
                      primary: true,
                    ),
                    FilledButton.tonal(
                      onPressed: () => go(3, meeting: live['id']),
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: deep,
                      ),
                      child: const Text('View roster'),
                    ),
                  ]),
                ] else
                  action(
                    'Start attendance',
                    'scan-line',
                    scanShortcut,
                    primary: true,
                  ),
              ]),
            ],
          ),
        ),
      ),
      color: powder,
      pad: 22,
    );
    return stack([
      title('Dashboard', DateFormat('EEEE, MMMM d, y').format(manila(now())), [
        if (MediaQuery.sizeOf(context).width > 800)
          action('Add student', 'user-plus', () => guard(() => editPerson())),
        action(
          'New session',
          'plus',
          () => guard(() => newMeeting()),
          primary: true,
        ),
      ]),
      LayoutBuilder(
        builder: (_, z) {
          final cols = z.maxWidth > 850 ? 4 : 2;
          return Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final w in stats)
                SizedBox(
                  width: (z.maxWidth - 12 * (cols - 1)) / cols,
                  child: w,
                ),
            ],
          );
        },
      ),
      split(
        feature,
        panel(
          stack([
            Row(
              children: [
                Expanded(child: heading('Today’s sessions (${list.length})')),
                TextButton(
                  onPressed: () => go(3),
                  child: const Text('View all'),
                ),
              ],
            ),
            if (list.isEmpty) hint('No meetings scheduled for today.'),
            for (final s in list) meetingTile(s, false),
          ], gap: 7),
        ),
      ),
      split(
        trend(
          b.meetings
              .where((s) => s['status'] == 'Closed')
              .take(7)
              .toList()
              .reversed
              .toList(),
        ),
        panel(
          stack([
            heading('Recent activity'),
            ...activity(4),
            TextButton(
              onPressed: () => go(9),
              child: const Text('View history'),
            ),
          ]),
        ),
      ),
      panel(
        stack([
          heading('Subject overview'),
          for (final s in b.subjects.where((s) => !s['archived']))
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: square('book-open'),
              title: Text(s['name']),
              subtitle: hint('${b.activeRoster(s).length} enrolled'),
              trailing: chip(
                tally(b.meetings.where((m) => m['subject_id'] == s['id']))
                    .percent(include),
              ),
              onTap: () => subjectDetail(s),
            ),
        ]),
      ),
      flow([
        action('Generate QR card', 'qr-code', () => go(4)),
        action('Analytics', 'chart-no-axes-combined', () => go(5)),
        action('Generate report', 'file-spreadsheet', () => go(6)),
      ]),
      hint(
        'Today’s counts include each subject meeting. Trends use closed meetings only.',
      ),
    ], gap: 18);
  }
}
