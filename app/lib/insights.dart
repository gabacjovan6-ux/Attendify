part of 'main.dart';

extension _Insights on _Desk {
  Widget trend(List<RowData> list) {
    final t = tally(list);
    final rates = list.map((s) => tally([s]).rate(include)).toList();
    return panel(
      stack([
        heading('Attendance trend'),
        flow([
          heading(t.percent(include), 26),
          hint('Across ${t.completed} completed meetings'),
        ]),
        if (list.isEmpty)
          hint('No completed meetings for this selection.')
        else ...[
          Semantics(
            label: [
              for (final (i, s) in list.indexed)
                '${s["day"]} ${rates[i] ?? "No rate"} percent',
            ].join(', '),
            child: SizedBox(
              height: 168,
              child: Row(
                children: [
                  const Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('100%'),
                      Text('75%'),
                      Text('50%'),
                      Text('25%'),
                      Text('0%'),
                    ],
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SizedBox.expand(
                      child: CustomPaint(painter: TrendPainter(rates)),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 6,
            children: [
              hint(list.first['day']),
              if (list.length > 1) hint(list.last['day']),
            ],
          ),
        ],
      ]),
    );
  }

  List<Widget> activity(int limit) {
    final events = rows(b.db['audit']);
    if (events.isEmpty) {
      final scans = [
        for (final s in b.meetings)
          for (final id in roster(s))
            if (s['marks'][id]?['source'] == 'scan')
              {
                'name': b.person(id)['name'],
                'time': s['marks'][id]['recorded_at'],
                'status': s['marks'][id]['status'],
                'code': b.subject(s['subject_id'])['code'],
              },
      ];
      scans.sort((x, y) => y['time'].compareTo(x['time']));
      return scans.isEmpty
          ? [hint('No activity yet.')]
          : [
              for (final s in scans.take(limit))
                ListTile(
                  dense: true,
                  leading: MediaQuery.sizeOf(context).width < 400
                      ? null
                      : CircleAvatar(
                          backgroundColor: powder,
                          child: Text(
                            s['name']
                                .toString()
                                .split(' ')
                                .map((w) => w.isEmpty ? '' : w[0])
                                .take(2)
                                .join(),
                            style: const TextStyle(color: deep, fontSize: 13),
                          ),
                        ),
                  contentPadding: EdgeInsets.zero,
                  title: Text(s['name']),
                  subtitle: hint('${s["code"]} · ${clock(s["time"])}'),
                  trailing: badge(s['status']),
                ),
            ];
    }
    return [
      for (final e in events.take(limit))
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: square('history'),
          title: Text('${e["action"]} · ${e["actor"]}'),
          subtitle: hint(
            [
              stamp(e['occurred_at']),
              if (e['details']?['student_id'] != null)
                b.person(e['details']['student_id'])['name'],
              if (e['details']?['prior'] != null)
                'From ${e["details"]["prior"]}',
              if (e['details']?['status'] != null)
                'To ${e["details"]["status"]}',
              if (e['reason'] != '') e['reason'],
            ].join(' · '),
          ),
        ),
    ];
  }

  Widget activityPage() => stack([
    title(
      'Activity history',
      'Recent actions, times and correction reasons.',
      [],
    ),
    panel(stack(activity(500), gap: 4)),
  ]);
  Widget tableView(String name, Grid grid) => panel(
    stack([
      heading(name),
      if (grid.length == 1)
        hint('No matching rows.')
      else if (MediaQuery.sizeOf(context).width < 610)
        _MobileTable(key: ValueKey(name), grid: grid)
      else
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columnSpacing: 24,
            columns: [
              for (final h in grid.first) DataColumn(label: Text(h.toString())),
            ],
            rows: [
              for (final r in grid.skip(1))
                DataRow(
                  cells: [
                    for (final v in r) DataCell(Text(v?.toString() ?? '—')),
                  ],
                ),
            ],
          ),
        ),
    ]),
  );
  Widget compare(String title, Map<String, double?> values) => panel(
    stack([
      heading(title),
      for (final e in values.entries)
        stack([
          Row(
            children: [
              Expanded(child: hint(e.key)),
              hint(e.value == null ? '—' : '${e.value!.toStringAsFixed(1)}%'),
            ],
          ),
          LinearProgressIndicator(
            value: (e.value ?? 0) / 100,
            backgroundColor: powder,
            color: muted,
            minHeight: 8,
            borderRadius: BorderRadius.circular(6),
          ),
        ], gap: 5),
    ]),
  );
  void clearReportFilters() {
    subFilter = personFilter = yearFilter = semesterFilter = monthFilter =
        meetingFilter = '';
    range = null;
    moreFilters = false;
  }

  Future<void> exportReport(Report r) async {
    if (reportBusy) return;
    final format = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: stack([
            heading('Download report', 22),
            hint('${r.type} · ${r.period}'),
            for (final f in [
              ('PDF', 'Print or share', 'file-text'),
              ('XLSX', 'Excel workbook with five sheets', 'file-spreadsheet'),
              ('CSV', 'Data from the preview table', 'file-down'),
            ])
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: square(f.$3),
                title: Text(f.$1),
                subtitle: Text(f.$2),
                trailing: glyph('download'),
                onTap: () => Navigator.pop(c, f.$1),
              ),
          ], gap: 7),
        ),
      ),
    );
    if (format == null || !mounted) return;
    update(() => reportBusy = true);
    try {
      if (b.queue.isNotEmpty) throw 'Synchronize pending changes first.';
      await b.act('export', {'type': '${r.type} · $format'});
      final name =
          'attendify-${r.type.toLowerCase().replaceAll(" ", "-")}-${today()}';
      switch (format) {
        case 'PDF':
          await download('$name.pdf', await reportPdf(r), 'application/pdf');
        case 'CSV':
          await download('$name.csv', csvBytes(r.primary), 'text/csv');
        case 'XLSX':
          await download(
            '$name.xlsx',
            workbook(r),
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          );
      }
    } finally {
      update(() => reportBusy = false);
    }
  }

  Widget reportPage() {
    final report = index == 6;
    final all = b.meetings.where((s) => s['status'] == 'Closed').toList();
    final filtered =
        all
            .where((s) {
              final sub = b.subject(s['subject_id']);
              final day = s['day'] as String;
              return (subFilter == '' || s['subject_id'] == subFilter) &&
                  (personFilter == '' || roster(s).contains(personFilter)) &&
                  (yearFilter == '' || sub['academic_year'] == yearFilter) &&
                  (semesterFilter == '' || sub['semester'] == semesterFilter) &&
                  (monthFilter == '' || day.startsWith(monthFilter)) &&
                  (meetingFilter == '' || s['id'] == meetingFilter) &&
                  (range == null ||
                      (day.compareTo(dateKey(range!.start)) >= 0 &&
                          day.compareTo(dateKey(range!.end)) <= 0));
            })
            .map(
              (s) => personFilter.isEmpty
                  ? s
                  : <String, dynamic>{
                      ...s,
                      'roster': [personFilter],
                    },
            )
            .toList()
          ..sort((x, y) => x['start_at'].compareTo(y['start_at']));
    final people = b.people
        .where((p) => personFilter == '' || p['id'] == personFilter)
        .toList();
    final period = filtered.isEmpty
        ? 'No meetings'
        : '${filtered.first["day"]} to ${filtered.last["day"]}';
    final r = Report(
      filtered,
      people,
      b.subjects,
      b.settings,
      reportType,
      period,
      include,
    );
    final t = r.totals;
    final months = filtered
        .map<String>((s) => s['day'].substring(0, 7))
        .toSet();
    String? issue;
    if (filtered.isEmpty) {
      issue = 'No closed meetings match these filters.';
    } else if (b.queue.isNotEmpty) {
      issue =
          'Provisional totals. Synchronize pending attendance before export.';
    } else if (report) {
      issue = switch (reportType) {
        'Individual student' when personFilter == '' => 'Choose one student.',
        'Monthly attendance' when monthFilter == '' => 'Choose a month.',
        'Semester attendance' when semesterFilter == '' || yearFilter == '' =>
          'Choose the academic year and semester.',
        'Session summary' when meetingFilter == '' => 'Choose one meeting.',
        _ => null,
      };
    }
    final requiredStudent = report && reportType == 'Individual student';
    final requiredMonth = report && reportType == 'Monthly attendance';
    final requiredTerm = report && reportType == 'Semester attendance';
    final requiredMeeting = report && reportType == 'Session summary';
    final optionalCount = [
      if (!requiredStudent) personFilter,
      if (!requiredMonth) monthFilter,
      if (!requiredTerm) ...[yearFilter, semesterFilter],
      if (!requiredMeeting) meetingFilter,
      if (range != null) 'range',
    ].where((v) => v.isNotEmpty).length;
    final bySubject =
        all
            .where((m) => subFilter.isEmpty || m['subject_id'] == subFilter)
            .toList()
          ..sort((a, b) => b['start_at'].compareTo(a['start_at']));
    Widget student() => choice(
      'Student',
      personFilter,
      {
        '': requiredStudent ? 'Choose a student' : 'All students',
        for (final p in b.people) p['id']: '${p["name"]} · ${p["number"]}',
      },
      (v) => update(() => personFilter = v),
      width: 360,
    );
    Widget month() => choice('Month', monthFilter, {
      '': requiredMonth ? 'Choose a month' : 'All months',
      for (final m in bySubject)
        m['day'].substring(0, 7): DateFormat('MMMM y')
            .format(DateTime.parse(m['day'])),
    }, (v) => update(() => monthFilter = v));
    Widget meeting() => choice(
      'Meeting',
      meetingFilter,
      {
        '': requiredMeeting ? 'Choose a meeting' : 'All meetings',
        for (final m in bySubject)
          m['id']:
              '${b.subject(m["subject_id"])["code"]} · ${stamp(m["start_at"])}',
      },
      (v) => update(() => meetingFilter = v),
      width: 365,
    );
    List<Widget> term() => [
      choice(
        'Academic year',
        yearFilter,
        {
          '': requiredTerm ? 'Choose a year' : 'All years',
          for (final sub in b.subjects)
            sub['academic_year']: sub['academic_year'],
        },
        (v) => update(() {
          yearFilter = v;
          semesterFilter = '';
        }),
      ),
      choice('Semester', semesterFilter, {
        '': requiredTerm ? 'Choose a semester' : 'All semesters',
        for (final sub in b.subjects.where(
          (sub) => yearFilter == '' || sub['academic_year'] == yearFilter,
        ))
          sub['semester']: sub['semester'],
      }, (v) => update(() => semesterFilter = v)),
    ];
    final explanation = switch (reportType) {
      'Individual student' => 'See one student’s attendance for each meeting.',
      'Monthly attendance' => 'Review the meetings in one month.',
      'Semester attendance' =>
        'Choose the year and semester to see each meeting.',
      'Absence monitoring' => 'See who was absent, when and how often.',
      'Session summary' => 'See the final roster for one closed meeting.',
      'Complete class' => 'Compare attendance rates across students.',
      _ => 'Compare attendance rates across subjects.',
    };
    return stack([
      Row(
        children: [
          Expanded(child: heading(report ? 'Reports' : 'Analytics', 27)),
          TextButton.icon(
            onPressed: () => go(report ? 5 : 6),
            icon: glyph(
              report ? 'chart-no-axes-combined' : 'file-spreadsheet',
              size: 17,
            ),
            label: Text(report ? 'Analytics' : 'Reports'),
          ),
        ],
      ),
      panel(
        stack([
          if (report) ...[
            choice(
              'Report type',
              reportType,
              {for (final type in reportKinds) type: type},
              (v) => update(() {
                if (v != reportType) {
                  reportType = v;
                  clearReportFilters();
                }
              }),
              width: double.infinity,
            ),
            hint(explanation),
          ],
          flow([
            choice(
              'Subject',
              subFilter,
              {
                '': 'All subjects',
                for (final sub in b.subjects)
                  sub['id']: '${sub["code"]} · ${sub["name"]}',
              },
              (v) => update(() {
                subFilter = v;
                meetingFilter = '';
                monthFilter = '';
              }),
              width: 370,
            ),
            if (requiredStudent) student(),
            if (requiredTerm) ...term(),
            if (requiredMonth) month(),
            if (requiredMeeting) meeting(),
          ]),
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => update(() => moreFilters = !moreFilters),
                    icon: glyph('sliders-horizontal', size: 17),
                    label: Text(
                      moreFilters
                          ? 'Hide filters'
                          : optionalCount == 0
                          ? 'More filters'
                          : 'Filters ($optionalCount)',
                    ),
                  ),
                ),
              ),
              TextButton(
                onPressed: () => update(clearReportFilters),
                child: const Text('Reset'),
              ),
            ],
          ),
          if (moreFilters) ...[
            flow([
              if (!requiredStudent) student(),
              if (!requiredTerm) ...term(),
              if (!requiredMonth) month(),
              if (!requiredMeeting) meeting(),
              action(
                range == null
                    ? 'Date range'
                    : '${dateKey(range!.start)} – ${dateKey(range!.end)}',
                'calendar-range',
                () async {
                  final v = await showDateRangePicker(
                    context: context,
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                    initialDateRange: range,
                  );
                  if (v != null) update(() => range = v);
                },
              ),
              if (range != null)
                TextButton(
                  onPressed: () => update(() => range = null),
                  child: const Text('Clear dates'),
                ),
            ]),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Include excused in rate'),
              subtitle: hint(
                'Late counts as attended. Include excused meetings in the denominator.',
              ),
              value: include,
              onChanged: (v) => update(() => include = v),
            ),
          ],
        ], gap: 10),
      ),
      if (issue != null)
        panel(
          Row(
            children: [
              square('info'),
              const SizedBox(width: 13),
              Expanded(child: Text(issue)),
            ],
          ),
        )
      else
        panel(
          stack([
            Row(
              children: [
                Expanded(child: heading('Attendance rate', 17)),
                heading(t.percent(include), 24),
              ],
            ),
            hint(
              '${t.completed} closed meetings · ${r.members.length} students\n$period · ${r.denominator}',
            ),
            if (t.total > 0)
              ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: Row(
                  children: [
                    for (final (j, n) in [
                      t.present,
                      t.lateCount,
                      t.absent,
                      t.excused,
                    ].indexed)
                      if (n > 0)
                        Expanded(
                          flex: n,
                          child: Container(
                            height: 10,
                            color: const [
                              Color(0xff389c81),
                              Color(0xffdfb041),
                              Color(0xffe89961),
                              Color(0xff9c8cd4),
                            ][j],
                          ),
                        ),
                  ],
                ),
              ),
            Row(
              children: [
                for (final (j, label) in [
                  'Present',
                  'Late',
                  'Absent',
                  'Excused',
                ].indexed)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          vertical: 11,
                          horizontal: 3,
                        ),
                        decoration: BoxDecoration(
                          color: [green, butter, peach, purple][j],
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: Column(
                          children: [
                            Text(
                              '${[t.present, t.lateCount, t.absent, t.excused][j]}',
                              style: const TextStyle(
                                fontSize: 20,
                                color: ink,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            FittedBox(
                              child: Text(
                                label,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            if (report)
              action(
                reportBusy ? 'Preparing file…' : 'Download report',
                'download',
                reportBusy ? null : () => guard(() => exportReport(r)),
                primary: true,
              ),
          ], gap: 12),
        ),
      if (report && issue == null)
        tableView('Preview · $reportType', r.primary)
      else if (!report && filtered.isNotEmpty) ...[
        split(
          trend(filtered),
          compare('Monthly attendance', {
            for (final m in months)
              m: tally(filtered.where((s) => s['day'].startsWith(m)))
                  .rate(include),
          }),
        ),
        tableView('Subject summary', r.subjectStats),
        tableView('Student attendance', r.individual),
        tableView('Attendance history', r.history),
        tableView('Absence monitoring', r.absence),
        compare('Student comparison', {
          for (final p in r.members)
            '${p["name"]} · ${p["number"]}': tally(
              filtered,
              student: p['id'],
            ).rate(include),
        }),
      ],
    ]);
  }

  Future<void> backup(bool restore) async {
    final data = restore ? await chooseFile() : null;
    if (restore && data == null) return;
    final fields = restore ? const ['password'] : const ['password', 'confirm_password'];
    final custom = restore
        ? const {'password': 'Backup password'}
        : const {'password': 'Backup password', 'confirm_password': 'Confirm password'};
    final f = await form(
      restore ? 'Restore encrypted backup' : 'Encrypted backup',
      fields,
      help: restore
          ? 'Enter the backup password. A lost password cannot be recovered.'
          : 'Use at least 12 characters. Store the password separately. A lost password cannot be recovered.',
      custom: custom,
    );
    if (f == null) return;
    final password = f['password'] ?? '';
    if (!restore && password != (f['confirm_password'] ?? '')) {
      throw 'Passwords do not match.';
    }
    if (restore) {
      final json = await readBackup(data!, password);
      if (await confirm(
        'Restore these records?',
        b.demo
            ? 'Replace the fictional workspace? A rollback snapshot is retained.'
            : 'Recover the same account’s pending queue and refresh accepted data from the server.',
      )) {
        await b.restore(json);
        go(0);
        say('Restore completed. Check synchronization.');
      }
    } else {
      final bytes = await protectBackup(b.backup(), password);
      await download(
        'attendify-${today()}.atb',
        bytes,
        'application/octet-stream',
      );
      say('Encrypted backup saved.');
    }
  }

  Widget settingsPage() => stack([
    title('Settings', 'Class and administrator profile', []),
    split(
      panel(
        stack([
          if ((b.settings['logo'] ?? '') != '')
            Image.memory(base64Decode(b.settings['logo']), height: 70),
          heading(b.settings['institution']),
          for (final f in settingsFields.skip(1))
            Text('${labels[f]} · ${b.settings[f]}'),
          action(
            'Edit class and profile',
            'pencil',
            () => guard(() async {
              final d = await form(
                'Class settings',
                settingsFields,
                initial: b.settings,
              );
              if (d != null) await b.act('settings', {...b.settings, ...d});
            }),
          ),
          action(
            'Choose institution logo',
            'graduation-cap',
            () => guard(() async {
              final bytes = await chooseFile();
              if (bytes == null) return;
              if (bytes.length > 2000000) {
                throw 'Choose a PNG or JPG below 2 MB.';
              }
              final image = im.decodeImage(bytes);
              if (image == null) throw 'Unsupported image.';
              final value = base64Encode(
                im.encodePng(im.copyResize(image, width: 160)),
              );
              if (value.length > 400000) throw 'Choose a smaller logo.';
              await b.act('settings', {...b.settings, 'logo': value});
            }),
          ),
        ]),
      ),
      panel(
        stack([
          heading('Device and data'),
          action('Switch theme', 'monitor', widget.toggle),
          action('Synchronization', 'cloud-upload', () => go(8)),
          action('Activity history', 'history', () => go(9)),
          action('Export attendance', 'file-down', () => go(6)),
          action(
            'Encrypted backup',
            'lock-keyhole',
            () => guard(() => backup(false)),
          ),
          if (!kIsWeb || b.demo)
            action(
              'Restore backup',
              'rotate-ccw',
              () => guard(() => backup(true)),
            ),
          if (b.demo && b.box['rollback'] != null)
            action(
              'Undo restore',
              'history',
              () => guard(() async {
                final next = clone(b.box);
                next['db'] = next.remove('rollback');
                await b.persist(next);
                go(0);
              }),
            ),
          if (!b.demo) action('Sign out', 'log-out', widget.logout),
        ]),
      ),
    ),
    if (!b.demo && widget.project != null && !widget.googleEnabled)
      panel(
        stack([
          heading('Google Drive'),
          hint(
            'Drive sync is off. Web and Android sync through Supabase. To set up the optional Drive copy, enable Google sign-in in Supabase and reopen Attendify online.',
          ),
        ]),
      ),
    if (!b.demo && widget.project != null && widget.googleEnabled)
      panel(
        stack([
          heading('Google Drive'),
          hint(
            'The phone and dashboard sync through Supabase. To keep an additional copy in Drive, one class administrator can install a 15-minute schedule in their Google account.',
          ),
          hint(
            'The private folder contains a readable copy of student names, IDs, institutional emails, subjects and attendance. Only enable this with school approval.',
          ),
          action(
            'Download Drive setup',
            'cloud-upload',
            () => guard(() async {
              final user = Supabase.instance.client.auth.currentUser;
              if (user == null || b.locked || !b.online) {
                throw 'Sign in and synchronize online first.';
              }
              final id = (b.remote! as Cloud).id;
              final bytes = await driveSetup(widget.project!, id, user.id);
              await download(
                'Attendify-Drive-${id.substring(0, 8)}.zip',
                bytes,
                'application/zip',
              );
            }),
          ),
          hint(
            'Extract the ZIP and follow Instructions.txt. Downloads alone do not activate Drive.',
          ),
          heading('Absence emails'),
          hint(
            b.settings['mail_ready'] == true
                ? 'Google sender connected. Last check ${stamp(b.settings["mail_checked_at"])}. Enable notices when creating each session.'
                : 'To email absent students, follow the optional Absences.gs instructions in the Drive setup ZIP. Only install once per class.',
          ),
          action(
            'Open Apps Script',
            'file-text',
            () => guard(() async {
              if (!await launchUrl(Uri.parse('https://script.google.com/'))) {
                throw 'Open script.google.com in your browser.';
              }
            }),
          ),
        ]),
      ),
    panel(
      stack([
        heading('Security and privacy'),
        action(
          'Terms & privacy',
          'shield-check',
          () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const NoticePage()),
          ),
        ),
        if (_android)
          action(
            'Camera permissions',
            'scan-line',
            () => guard(() => _cameraBridge.invokeMethod<void>('openSettings')),
          ),
        hint(
          b.demo
              ? 'This local demo has no sign-in. Use fictional data only. A browser reset can remove it.'
              : 'Authorized administrators only. Use a screen lock, protect downloaded cards and reports, and synchronize before changing accounts.',
        ),
        if (b.demo)
          action(
            'Reset fictional class',
            'rotate-ccw',
            () => guard(() async {
              if (await confirm(
                'Reset demo?',
                'All local demo edits will be replaced with fictional data.',
              )) {
                await b.persist({...b.box, 'db': sampleClass()});
                go(0);
              }
            }),
          ),
        TextButton(
          onPressed: () =>
              showLicensePage(context: context, applicationName: 'attendify.'),
          child: const Text('Open source licenses'),
        ),
      ]),
    ),
  ]);
  Widget syncPage() => stack([
    title(
      'Synchronization',
      b.demo
          ? 'Local fictional class · No cloud connection'
          : b.online
          ? 'Connected to Supabase'
          : 'Offline or waiting for connection',
      [],
    ),
    panel(
      stack([
        flow([
          chip('${b.queue.length} pending'),
          chip('${b.box["synced"]} synced', green),
          chip('${b.box["failed"] ?? 0} failed', peach),
        ]),
        hint('Last synchronization · ${stamp(b.box["last"])}'),
        if (b.warning != null) Text(b.warning!),
        if (!b.demo)
          action(
            b.working ? 'Synchronizing…' : 'Synchronize now',
            'refresh-cw',
            b.working ? null : () => guard(b.sync),
            primary: true,
          ),
        if (b.conflict) ...[
          heading('Review required'),
          Text(b.box['conflict']),
          action(
            'Compare server decision',
            'eye',
            () => guard(() async {
              final remote = await b.remote!.snapshot(b.device);
              final e = b.queue.first, d = e['data'];
              final r = rows(remote['sessions'])
                  .where((s) => s['id'] == d['id'])
                  .firstOrNull;
              final formData = await form(
                'Resolve queued changes',
                ['reason'],
                help:
                    'Phone · ${e["kind"]} ${d["status"] ?? ""} at ${stamp(e["at"])}\nServer · ${r?["status"] ?? "Meeting missing"} ${r?["marks"]?[d["student_id"]]?["status"] ?? ""}\nAccepting the server archives ALL ${b.queue.length} pending commands locally. Review and re-enter valid corrections from the archived list.',
                submit: 'Archive queue and accept server',
              );
              if (formData != null) await b.resolve(formData['reason']);
            }),
          ),
        ],
        heading('Pending changes'),
        if (b.queue.isEmpty) hint('No changes waiting.'),
        for (final e in b.queue) eventLine(e),
        for (final review in b.box['reviews']) ...[
          heading('Archived proposals · ${stamp(review["at"])}'),
          hint(review['reason']),
          for (final e in rows(review['events'])) eventLine(e),
        ],
        heading('Sync history'),
        for (final e in b.history.take(100))
          hint('${stamp(e["at"])} · ${e["result"]}'),
      ]),
    ),
  ]);
  Widget eventLine(RowData e) {
    final d = e['data'];
    final id = d['student_id'];
    final p = b.people.where((p) => p['id'] == id).firstOrNull;
    return hint(
      '${stamp(e["at"])} · ${e["kind"]} ${p?["name"] ?? ""} ${d["status"] ?? ""} ${d["reason"] ?? ""} · Meeting ${d["id"]}',
    );
  }
}

class TrendPainter extends CustomPainter {
  final List<double?> values;
  TrendPainter(this.values);
  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = soft.withAlpha(110)
      ..strokeWidth = 1;
    final brush = Paint()
      ..color = muted
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (int i = 0; i <= 4; i++) {
      final y = 6 + (size.height - 12) * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    Offset? last;
    for (final (i, n) in values.indexed) {
      if (n == null) {
        last = null;
        continue;
      }
      final p = Offset(
        values.length == 1
            ? size.width / 2
            : 5 + i * (size.width - 10) / (values.length - 1),
        6 + (size.height - 12) * (1 - n / 100),
      );
      if (last != null) {
        final area = Path()
          ..moveTo(last.dx, size.height - 6)
          ..lineTo(last.dx, last.dy)
          ..lineTo(p.dx, p.dy)
          ..lineTo(p.dx, size.height - 6)
          ..close();
        canvas.drawPath(
          area,
          Paint()
            ..shader = ui.Gradient.linear(
              const Offset(0, 0),
              Offset(0, size.height),
              [soft.withAlpha(125), powder.withAlpha(18)],
            ),
        );
        canvas.drawLine(last, p, brush);
      }
      canvas.drawCircle(p, 4, brush);
      last = p;
    }
  }

  @override
  bool shouldRepaint(TrendPainter old) => !listEquals(values, old.values);
}

class _MobileTable extends StatefulWidget {
  final Grid grid;
  const _MobileTable({super.key, required this.grid});
  @override
  State<_MobileTable> createState() => _MobileTableState();
}

class _MobileTableState extends State<_MobileTable> {
  int count = 6;
  @override
  Widget build(BuildContext context) {
    final grid = widget.grid;
    return stack([
      for (final row in grid.skip(1).take(count)) ...[
        Text(
          row.first.toString(),
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        for (int j = 1; j < row.length; j++)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 4, child: hint(grid.first[j].toString())),
              const SizedBox(width: 8),
              Expanded(
                flex: 6,
                child: Text(
                  row[j]?.toString() ?? '—',
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        const Divider(),
      ],
      if (grid.length - 1 > count)
        TextButton(
          onPressed: () => setState(() => count += 10),
          child: Text('Show more · ${grid.length - 1 - count} remaining'),
        ),
    ], gap: 7);
  }
}
