part of 'main.dart';

extension _Attendance on _Desk {
  Future<void> newMeeting([RowData? chosen]) async {
    final available = b.subjects.where((s) => !s['archived']).toList();
    if (available.isEmpty) {
      go(2);
      throw 'Create a subject and enroll students first.';
    }
    String id = chosen?['id'] ?? available.first['id'];
    DateTime date = manila(now());
    var time = TimeOfDay(hour: date.hour, minute: date.minute);
    int length = 90;
    bool open = true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          scrollable: true,
          title: heading('New attendance session'),
          content: SizedBox(
            width: 420,
            child: stack([
              choice(
                'Subject',
                id,
                {for (final s in available) s['id']: s['name']},
                (v) => set(() => id = v),
                width: 420,
              ),
              hint(
                '${b.activeRoster(b.subject(id)).length} enrolled · Times in Manila',
              ),
              flow([
                action(
                  DateFormat('MMM d, y').format(date),
                  'calendar-days',
                  () async {
                    final day = await showDatePicker(
                      context: c,
                      initialDate: date,
                      firstDate: DateTime(2000),
                      lastDate: DateTime(2100),
                    );
                    if (day != null) set(() => date = day);
                  },
                ),
                action(time.format(c), 'clock-3', () async {
                  final value = await showTimePicker(
                    context: c,
                    initialTime: time,
                  );
                  if (value != null) set(() => time = value);
                }),
              ]),
              choice('Duration', '$length', {
                for (final n in [30, 45, 60, 75, 90, 120, 150, 180, 240])
                  '$n': '$n minutes',
              }, (v) => set(() => length = int.parse(v))),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Open immediately'),
                subtitle: hint(
                  open
                      ? 'Capture the current subject roster.'
                      : 'Keep scheduled until started.',
                ),
                value: open,
                onChanged: (v) => set(() => open = v),
              ),
            ]),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Create session'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final sub = b.subject(id);
    final start = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    final data = meetingData(
      {...sub, 'roster': b.activeRoster(sub)},
      start,
      start.add(Duration(minutes: length)),
      open,
    );
    await b.act('session', data);
    go(3, meeting: data['id']);
  }

  void scanShortcut() {
    final options = b.meetings.where((s) => s['status'] == 'Open').toList();
    if (options.length == 1) {
      scanner(options.first);
      return;
    }
    if (options.isEmpty) {
      go(3);
      say('Start a scheduled meeting or create a session.');
      return;
    }
    showDialog<void>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const Text('Choose an open meeting'),
        children: [
          for (final s in options)
            SimpleDialogOption(
              onPressed: () {
                Navigator.pop(c);
                scanner(s);
              },
              child: Text(
                '${b.subject(s["subject_id"])["name"]} · ${stamp(s["start_at"])}',
              ),
            ),
        ],
      ),
    );
  }

  void scanner(RowData s) {
    go(3, meeting: s['id']);
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ScanPage(book: b, id: s['id']),
      ),
    );
  }

  Widget meetingTile(RowData s, bool showDate) {
    final sub = b.subject(s['subject_id']);
    final i = b.subjects.indexOf(sub);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: MediaQuery.sizeOf(context).width > 450
          ? square(subIcons[i % 5], tones[i % 5])
          : null,
      title: Text(
        sub['name'],
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      ),
      subtitle: hint(
        '${showDate ? stamp(s["start_at"]) : clock(s["start_at"])} – ${clock(s["end_at"])}',
      ),
      trailing: badge(s['status']),
      onTap: () => go(3, meeting: s['id']),
    );
  }

  RowData command(RowData s) => {'id': s['id'], 'generation': s['generation']};
  Future<void> correct(RowData s, String id) async {
    final old = s['marks'][id];
    final choices = statuses
        .where(
          (v) =>
              v != old?['status'] && (v != 'Absent' || s['status'] == 'Closed'),
        )
        .toList();
    String mark = choices.first;
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        title: heading(b.person(id)['name']),
        content: SizedBox(
          width: 380,
          child: stack([
            hint('Current decision · ${old?["status"] ?? "Unscanned"}'),
            choice('New decision', mark, {
              for (final v in choices) v: v,
            }, (v) => mark = v),
            TextField(
              controller: reason,
              decoration: const InputDecoration(
                labelText: 'Reason for this change',
              ),
              maxLines: 3,
            ),
          ]),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Save attendance'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    if (reason.text.trim().isEmpty) throw 'A reason is required.';
    await b.act('manual', {
      ...command(s),
      'status': mark,
      'student_id': id,
      'version': old?['version'] ?? 0,
      'session_status': s['status'],
      'reason': reason.text.trim(),
    });
    say('Attendance updated. The original decision remains in history.');
  }

  Widget sessionsPage() {
    if (meetingId == null || !b.meetings.any((s) => s['id'] == meetingId)) {
      final list = [...b.meetings]
        ..sort((a, z) => z['start_at'].compareTo(a['start_at']));
      return stack([
        title(
          'Attendance sessions',
          'Choose a meeting to review its own roster.',
          [
            action(
              'New session',
              'plus',
              () => guard(() => newMeeting()),
              primary: true,
            ),
          ],
        ),
        panel(
          stack([
            if (list.isEmpty) hint('No meetings yet.'),
            for (final s in list) meetingTile(s, true),
          ], gap: 6),
        ),
      ]);
    }
    final s = b.meeting(meetingId!), sub = b.subject(s['subject_id']);
    final t = tally([s], live: true);
    final scheduled = s['status'] == 'Scheduled';
    final ids = scheduled ? b.activeRoster(sub) : roster(s);
    return stack([
      flow([
        action('All meetings', 'calendar-days', () => go(3)),
        badge(s['status']),
      ]),
      title(sub['name'], '${stamp(s["start_at"])} – ${clock(s["end_at"])}', [
        if (scheduled)
          action(
            'Start session',
            'play',
            () => guard(() async {
              await b.act('open', {
                ...command(s),
                'roster': b.activeRoster(sub),
              });
            }),
            primary: true,
          )
        else if (s['status'] == 'Open') ...[
          action('Scan QR code', 'scan-line', () => scanner(s), primary: true),
          action(
            'Close session',
            'clipboard-check',
            () => guard(() async {
              if (await confirm(
                'Close session?',
                '${t.waiting} unscanned students will be marked absent. ${t.present} present and ${t.excused} excused stay unchanged.',
                ok: 'Close session',
              )) {
                await b.act('close', command(s));
                update(() => rosterFilter = '');
              }
            }),
          ),
        ] else
          action(
            'Reopen',
            'rotate-ccw',
            () => guard(() async {
              final d = await form(
                'Reopen meeting',
                ['reason'],
                help: 'Only automatic absences return to unscanned. Manual corrections remain.',
              );
              if (d != null) {
                await b.act('reopen', {...command(s), ...d});
                update(() => rosterFilter = '');
              }
            }),
          ),
      ]),
      if (!scheduled)
        flow([
          chip('${t.present} present', green),
          chip('${t.waiting} unscanned'),
          chip('${t.absent} absent', peach),
          chip('${t.excused} excused', purple),
        ]),
      panel(
        stack([
          flow([
            heading('Roster · ${ids.length}'),
            if (!scheduled)
              choice('Show', rosterFilter, {
                '': 'Everyone',
                'Unscanned': 'Unscanned',
                for (final x in statuses) x: x,
              }, (v) => update(() => rosterFilter = v)),
          ]),
          if (scheduled)
            hint('Starting a session captures the current enrollment list.')
          else
            hint(
              'Select a student for manual attendance or a correction. Every change requires a reason.',
            ),
          for (final id in ids)
            if (rosterFilter == '' ||
                (s['marks'][id]?['status'] ?? 'Unscanned') == rosterFilter)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(b.person(id)['name']),
                subtitle: hint(
                  '${b.person(id)["number"]}${s["marks"][id] == null ? "" : " · ${clock(s['marks'][id]['recorded_at'])}"}',
                ),
                trailing: scheduled
                    ? null
                    : badge(s['marks'][id]?['status'] ?? 'Unscanned'),
                onTap: scheduled ? null : () => guard(() => correct(s, id)),
              ),
        ], gap: 6),
      ),
    ]);
  }
}

class ScanPage extends StatefulWidget {
  final Book book;
  final String id;
  const ScanPage({super.key, required this.book, required this.id});
  @override
  State<ScanPage> createState() => _ScanState();
}

class _ScanState extends State<ScanPage> {
  final camera = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.normal,
  );
  String result = 'Hold one student card inside the frame.', last = '';
  bool busy = false, ok = false;
  DateTime? seen;
  @override
  void dispose() {
    camera.dispose();
    super.dispose();
  }

  Future<void> handle(String code) async {
    if (busy || !mounted) return;
    final t = DateTime.now();
    if (code == last && seen != null && t.difference(seen!).inSeconds < 3) {
      return;
    }
    last = code;
    seen = t;
    busy = true;
    final b = widget.book;
    try {
      final s = b.meeting(widget.id);
      final pid = identify(b.db, s, code);
      final p = b.person(pid);
      await b.act('scan', {
        'id': widget.id,
        'student_id': pid,
        'generation': s['generation'],
        'proof': code,
      });
      final mark = b.meeting(widget.id)['marks'][pid];
      result =
          'PRESENT · ${p["name"]} · ${p["number"]}\n${b.subject(s["subject_id"])["name"]} · ${stamp(mark["recorded_at"])}\n${b.demo
              ? "Saved in demo"
              : b.queue.isEmpty
              ? "Synced"
              : "Saved on device"}';
      ok = true;
      unawaited(HapticFeedback.mediumImpact());
    } catch (e) {
      ok = false;
      result = message(e);
    } finally {
      busy = false;
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.book,
    builder: (_, child) {
      final b = widget.book;
      if (b.locked) {
        return const Scaffold(body: Center(child: Text('Access revoked.')));
      }
      if (!b.meetings.any((m) => m['id'] == widget.id)) {
        return Scaffold(
          appBar: AppBar(),
          body: const Center(
            child: Text('This session is no longer available.'),
          ),
        );
      }
      final s = b.meeting(widget.id);
      final t = tally([s], live: true);
      final latest =
          roster(s).where((i) => s['marks'][i]?['source'] == 'scan').toList()
            ..sort(
              (x, y) => s['marks'][y]['recorded_at'].compareTo(
                s['marks'][x]['recorded_at'],
              ),
            );
      return Scaffold(
        appBar: AppBar(
          leading: tool('chevron-left', 'Back', () => Navigator.pop(context)),
          title: Text(b.subject(s['subject_id'])['name']),
        ),
        body: SafeArea(
          top: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: stack([
                    flow([
                      heading('${t.present} / ${t.total} present'),
                      chip('${t.waiting} left'),
                      badge(s['status']),
                    ]),
                    hint(
                      '${s["day"]} · ${b.demo
                          ? "Demo"
                          : b.online
                          ? "Online"
                          : "Offline"} · ${b.queue.length} pending',
                    ),
                    if (s['status'] == 'Open')
                      ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: SizedBox(
                          height: 285,
                          child: MobileScanner(
                            controller: camera,
                            onDetect: (r) {
                              final raw = r.barcodes.firstOrNull?.rawValue;
                              if (raw != null) unawaited(handle(raw));
                            },
                            errorBuilder: (_, e) => ColoredBox(
                              color: ink,
                              child: Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(20),
                                  child: stack([
                                    const Text(
                                      'Camera unavailable. Allow camera access in device or browser settings, then retry. Web scanning requires HTTPS or localhost.',
                                      style: TextStyle(color: Colors.white),
                                      textAlign: TextAlign.center,
                                    ),
                                    if (_android)
                                      TextButton(
                                        onPressed: () => guard(
                                          () =>
                                              _cameraBridge.invokeMethod<void>(
                                                'openSettings',
                                              ),
                                        ),
                                        child: const Text(
                                          'Camera settings',
                                          style: TextStyle(color: Colors.white),
                                        ),
                                      ),
                                    action(
                                      'Retry camera',
                                      'refresh-cw',
                                      () => guard(() async {
                                        await camera.stop();
                                        await camera.start();
                                      }),
                                      primary: true,
                                    ),
                                  ]),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    Semantics(
                      liveRegion: true,
                      child: panel(
                        Text(
                          result,
                          style: const TextStyle(
                            color: ink,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        color: ok ? green : butter,
                      ),
                    ),
                    action(
                      'Manual entry · View roster',
                      'pencil',
                      () => Navigator.pop(context),
                    ),
                    if (b.demo)
                      action('Test next sample card', 'qr-code', () {
                        final id = roster(s)
                            .where(
                              (i) =>
                                  s['marks'][i] == null &&
                                  b.person(i)['sampleProof'] != null,
                            )
                            .firstOrNull;
                        if (id != null) {
                          unawaited(handle(b.person(id)['sampleProof']));
                        } else {
                          say('No remaining sample cards.');
                        }
                      }),
                    heading('Scan history'),
                    for (final i in latest)
                      ListTile(
                        title: Text(b.person(i)['name']),
                        subtitle: Text(b.person(i)['number']),
                        trailing: Text(clock(s['marks'][i]['recorded_at'])),
                      ),
                  ]),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
