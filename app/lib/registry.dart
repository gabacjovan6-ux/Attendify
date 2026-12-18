part of 'main.dart';

extension _Registry on _Desk {
  Future<void> editPerson([RowData? p]) async {
    final res = await form(
      p == null ? 'Add student' : 'Edit student',
      studentFields,
      initial: p ?? b.settings,
    );
    if (res == null) return;
    res.addAll({'id': p?['id'] ?? uuid(), 'edit': p != null});
    validateStudent(res, b.people);
    await b.act('student', res);
    say('Student saved.');
  }

  Future<void> importCSV() async {
    final data = await chooseFile();
    if (data == null) return;
    final parsed = parseStudents(data, b.people);
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: heading('CSV preview · ${parsed.people.length} valid'),
        content: SizedBox(
          width: 500,
          child: SingleChildScrollView(
            child: stack([
              if (parsed.errors.isNotEmpty)
                Text(
                  'Fix all errors before saving.\n${parsed.errors.join("\n")}',
                  style: TextStyle(color: Theme.of(c).colorScheme.error),
                ),
              for (final p in parsed.people)
                ListTile(
                  title: Text('${p["number"]} · ${p["name"]}'),
                  subtitle: Text(
                    '${p["email"]} · ${p["program"]} ${p["year_level"]}-${p["section"]}',
                  ),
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
            onPressed: parsed.errors.isEmpty
                ? () => Navigator.pop(c, true)
                : null,
            child: const Text('Register all'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await b.act('import', {'rows': parsed.people});
      say('Registered ${parsed.people.length} students.');
    }
  }

  Widget filterChoice(
    String label,
    String value,
    Iterable<dynamic> values,
    ValueChanged<String> f,
  ) => choice(
    label,
    value,
    {'': 'All', for (final s in values.toSet()) s.toString(): s.toString()},
    (s) => update(() => f(s)),
    width: 155,
  );
  Widget studentsPage() {
    if (profileId != null) {
      final p = b.person(profileId!);
      final t = tally(b.meetings, student: profileId);
      return stack([
        flow([
          action('All students', 'users', () => update(() => profileId = null)),
          badge(p['archived'] ? 'Archived' : 'Active'),
        ]),
        title(p['name'], p['number'], [
          action('Edit', 'pencil', () => guard(() => editPerson(p))),
          action(
            'ID card preview',
            'qr-code',
            p['archived'] ? null : () => go(4, student: p['id']),
            primary: true,
          ),
        ]),
        panel(
          stack([
            for (final f in studentFields) Text('${labels[f]}    ${p[f]}'),
            hint('Registered ${stamp(p["created_at"])}'),
            hint('Student ID · ${p["id"]}'),
            hint(
              p['digest'] == null
                  ? 'QR revoked'
                  : 'Card expires · ${stamp(p["expires"])}',
            ),
            heading('Subjects'),
            for (final s in b.subjects.where(
              (s) => roster(s).contains(p['id']),
            ))
              Text(s['name']),
            heading('Closed meetings'),
            flow([
              chip('${t.present} present', green),
              chip('${t.lateCount} late', butter),
              chip('${t.absent} absent', peach),
              chip('${t.excused} excused', purple),
              chip(t.percent(include)),
            ]),
            for (final s in b.meetings.where(
              (s) => s['status'] == 'Closed' && roster(s).contains(profileId),
            ))
              ListTile(
                title: Text(b.subject(s['subject_id'])['name']),
                subtitle: Text(s['day']),
                trailing: badge(s['marks'][p['id']]['status']),
              ),
            action(
              p['archived'] ? 'Restore student' : 'Archive student',
              'folder-open',
              () => guard(() async {
                if (!await confirm(
                  'Change registration?',
                  'Existing attendance will remain in history.',
                )) {
                  return;
                }
                await b.act('archiveStudent', {
                  'id': p['id'],
                  'archived': !p['archived'],
                });
                update(() => profileId = null);
              }),
            ),
          ]),
        ),
      ]);
    }
    final list = b.people
        .where(
          (s) =>
              s['archived'] == archived &&
              '${s["name"]} ${s["number"]}'.toLowerCase().contains(
                term.toLowerCase(),
              ) &&
              (program == '' || s['program'] == program) &&
              (level == '' || s['year_level'] == level) &&
              (section == '' || s['section'] == section),
        )
        .toList();
    return stack([
      title('Students', '${list.length} matching registrations', [
        action(
          'Add student',
          'user-plus',
          () => guard(() => editPerson()),
          primary: true,
        ),
        action('Import CSV', 'cloud-upload', () => guard(importCSV)),
        action(
          'Template',
          'file-down',
          () => guard(
            () => download(
              'students-template.csv',
              csvBytes([template]),
              'text/csv',
            ),
          ),
        ),
        action(
          'Export CSV',
          'download',
          () => guard(() async {
            await b.act('export', {'type': 'Registry'});
            await download(
              'students.csv',
              csvBytes(studentGrid(list)),
              'text/csv',
            );
          }),
        ),
      ]),
      panel(
        stack([
          TextField(
            onChanged: (s) => update(() => term = s.trim()),
            decoration: InputDecoration(
              labelText: 'Find a name or student number',
              prefixIcon: Padding(
                padding: const EdgeInsets.all(12),
                child: glyph('search'),
              ),
            ),
          ),
          flow([
            filterChoice(
              'Program',
              program,
              b.people.map((x) => x['program']),
              (v) => program = v,
            ),
            filterChoice(
              'Year level',
              level,
              b.people.map((x) => x['year_level']),
              (v) => level = v,
            ),
            filterChoice(
              'Section',
              section,
              b.people.map((x) => x['section']),
              (v) => section = v,
            ),
            FilterChip(
              label: const Text('Archived'),
              selected: archived,
              onSelected: (v) => update(() => archived = v),
            ),
          ]),
          if (list.isEmpty)
            hint(
              'No matching students. Try another filter or register a student.',
            ),
          for (final (i, p) in list.indexed)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: tones[i % 5],
                child: Text(
                  p['name'].toString().substring(0, 1),
                  style: const TextStyle(color: deep),
                ),
              ),
              title: Text(p['name']),
              subtitle: hint(
                '${p["number"]} · ${p["program"]} ${p["year_level"]}-${p["section"]}',
              ),
              onTap: () {
                update(() => profileId = p['id']);
                if (scroll.hasClients) scroll.jumpTo(0);
              },
              trailing: archived
                  ? badge('Archived')
                  : tool(
                      'qr-code',
                      'ID card preview',
                      () => go(4, student: p['id']),
                    ),
            ),
        ], gap: 8),
      ),
    ]);
  }

  Future<void> editSubject([RowData? sub]) async {
    final res = await form(
      sub == null ? 'Add subject' : 'Edit subject',
      subjectFields,
      initial: sub ?? b.settings,
      custom: {'name': 'Subject name'},
    );
    if (res != null) {
      await b.act('subject', {
        ...res,
        'edit': sub != null,
        'id': sub?['id'] ?? uuid(),
      });
    }
  }

  Future<void> enrollment(RowData sub) async {
    final ids = b.activeRoster(sub).toSet();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: heading('Enroll students · ${ids.length}'),
          content: SizedBox(
            width: 500,
            height: 460,
            child: ListView(
              children: [
                flow([
                  TextButton(
                    onPressed: () => set(
                      () => ids.addAll(
                        b.people
                            .where((p) => !p['archived'])
                            .map<String>((p) => p['id']),
                      ),
                    ),
                    child: const Text('Select all'),
                  ),
                  TextButton(
                    onPressed: () => set(() => ids.clear()),
                    child: const Text('Clear'),
                  ),
                ]),
                for (final p in b.people.where((p) => !p['archived']))
                  CheckboxListTile(
                    title: Text(p['name']),
                    subtitle: Text(p['number']),
                    value: ids.contains(p['id']),
                    onChanged: (v) => set(() {
                      if (v == true) {
                        ids.add(p['id']);
                      } else {
                        ids.remove(p['id']);
                      }
                    }),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Save roster'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      await b.act('enroll', {'id': sub['id'], 'roster': ids.toList()});
    }
  }

  void subjectDetail(RowData s) {
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: heading(s['name']),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: stack([
              hint('${s["code"]} · ${s["instructor"]} · ${s["schedule"]}'),
              heading('Enrolled students'),
              for (final id in b.activeRoster(s)) Text(b.person(id)['name']),
              heading('Meetings'),
              for (final m in b.meetings.where(
                (m) => m['subject_id'] == s['id'],
              ))
                ListTile(
                  title: Text(stamp(m['start_at'])),
                  trailing: badge(m['status']),
                  onTap: () {
                    Navigator.pop(c);
                    go(3, meeting: m['id']);
                  },
                ),
            ]),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  Widget subjectsPage() => stack([
    title('Subjects', 'Enrollment changes apply to future meetings.', [
      action(
        'Add subject',
        'plus',
        () => guard(() => editSubject()),
        primary: true,
      ),
    ]),
    flow([
      FilterChip(
        label: const Text('Archived subjects'),
        selected: archived,
        onSelected: (v) => update(() => archived = v),
      ),
    ]),
    if (!b.subjects.any((s) => s['archived'] == archived))
      hint('No subjects here yet.'),
    for (final (i, s)
        in b.subjects.where((s) => s['archived'] == archived).indexed)
      panel(
        stack([
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: square(subIcons[i % 5], tones[i % 5]),
            title: heading(s['name']),
            subtitle: hint(
              '${s["code"]} · ${s["schedule"]} · ${s["academic_year"]} · ${s["semester"]}\n${b.activeRoster(s).length} enrolled',
            ),
            onTap: () => subjectDetail(s),
          ),
          flow([
            action('Details', 'book-open', () => subjectDetail(s)),
            if (!archived) ...[
              action('Enrollment', 'users', () => guard(() => enrollment(s))),
              action(
                'Start session',
                'plus',
                () => guard(() => newMeeting(s)),
                primary: true,
              ),
              tool('pencil', 'Edit subject', () => guard(() => editSubject(s))),
            ],
            action(
              archived ? 'Restore' : 'Archive',
              'folder-open',
              () => guard(() async {
                if (await confirm(
                  'Change subject status?',
                  'Past sessions will stay in the reports.',
                )) {
                  await b.act('archiveSubject', {
                    'id': s['id'],
                    'archived': !archived,
                  });
                }
              }),
            ),
          ]),
        ]),
      ),
  ]);
  Widget cardsPage() {
    final list = b.people.where((p) => p['archived'] != true).toList();
    if (list.isEmpty) {
      return stack([
        heading('ID card generator', 25),
        hint('Register a student to issue a QR card.'),
        action('Go to students', 'users', () => go(1)),
      ]);
    }
    final p = list.where((x) => x['id'] == qrStudent).firstOrNull ?? list.first;
    return stack([
      title('ID card generator', 'Share each ID only with its owner.', []),
      Row(
        children: [
          for (final (i, label) in ['One student', 'Multiple students'].indexed)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: TextButton(
                  onPressed: () => update(() => bulkCards = i == 1),
                  style: TextButton.styleFrom(
                    backgroundColor: bulkCards == (i == 1)
                        ? powder
                        : Theme.of(context).colorScheme.surface,
                    foregroundColor: bulkCards == (i == 1)
                        ? deep
                        : Theme.of(context).colorScheme.onSurface,
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(label, textAlign: TextAlign.center),
                ),
              ),
            ),
        ],
      ),
      if (bulkCards)
        _BatchCards(book: b, students: list)
      else
        Column(
          children: [
            choice(
              'Student',
              p['id'],
              {for (final x in list) x['id']: '${x["name"]} · ${x["number"]}'},
              (v) => update(() => qrStudent = v),
              width: 510,
            ),
            const SizedBox(height: 16),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 510),
                child: stack([
                  StudentCard(key: ValueKey(cardIdentity(p)), book: b, p: p),
                  panel(
                    stack([
                      heading('Card access', 16),
                      hint(
                        p['digest'] == null
                            ? 'Revoked'
                            : 'Expires ${stamp(p["expires"])}',
                      ),
                      flow([
                        for (final k in ['rotate', 'revoke'])
                          action(
                            k == 'rotate' ? 'Regenerate' : 'Revoke',
                            k == 'rotate' ? 'refresh-cw' : 'lock-keyhole',
                            p['digest'] == null && k == 'revoke'
                                ? null
                                : () => guard(() async {
                                    if (await confirm(
                                      k == 'rotate'
                                          ? 'Generate a new QR code?'
                                          : 'Revoke this QR code?',
                                      'The old card will stop working. Offline scanners learn about this on their next sync.',
                                    )) {
                                      await b.act(k, {'id': p['id']});
                                    }
                                  }),
                          ),
                      ]),
                    ]),
                  ),
                ]),
              ),
            ),
          ],
        ),
    ]);
  }
}

class StudentCard extends StatefulWidget {
  final Book book;
  final RowData p;
  const StudentCard({super.key, required this.book, required this.p});
  @override
  State<StudentCard> createState() => _CardState();
}

typedef _CardPreview = ({Uint8List png, String proof});

class _CardState extends State<StudentCard> {
  late Future<_CardPreview?> preview = load();
  bool busy = false;
  Future<_CardPreview?> load() async {
    final p = widget.p;
    final proof = (await widget.book.cards([p['id']]))[p['id']];
    if (proof == null) return null;
    return (png: await cardImage(p, proof, false), proof: proof as String);
  }

  Future<void> save(String fmt, _CardPreview view) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final p = widget.p;
      final proof = (await widget.book.cards([p['id']]))[p['id']];
      if (proof != view.proof || !mounted) {
        throw 'Card changed or expired. Refresh the preview.';
      }
      final bytes = switch (fmt) {
        'PDF' => await cardsPdf([p], {p['id']: proof}),
        'JPG' => await cardImage(p, proof, true),
        _ => view.png,
      };
      if (!mounted || widget.book.locked) return;
      checkCardSelection([p], widget.book.people);
      await download(
        '${cardBase(p)}.${fmt.toLowerCase()}',
        bytes,
        fmt == 'PDF'
            ? 'application/pdf'
            : fmt == 'JPG'
            ? 'image/jpeg'
            : 'image/png',
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_CardPreview?>(
    future: preview,
    builder: (_, snap) {
      if (snap.hasError) {
        return panel(
          stack([
            hint(message(snap.error!)),
            action(
              'Retry',
              'refresh-cw',
              () => setState(() => preview = load()),
            ),
          ]),
        );
      }
      if (snap.connectionState != ConnectionState.done) {
        return const _Bones(height: 355);
      }
      final view = snap.data;
      if (view == null) {
        return panel(
          hint('Card expired or revoked. Regenerate to issue a new one.'),
        );
      }
      return stack([
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 286),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                boxShadow: const [
                  BoxShadow(
                    blurRadius: 22,
                    offset: Offset(0, 7),
                    color: Color(0x19244575),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: AspectRatio(
                  aspectRatio: idCardWidth / idCardHeight,
                  child: Image.memory(
                    view.png,
                    semanticLabel:
                        'Student ID for ${widget.p["name"]}, ${cardClassLine(widget.p)}, ${widget.p["number"]}, ${widget.p["email"]}',
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 1),
        Row(
          children: [
            for (final format in ['PNG', 'JPG', 'PDF'])
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                    ),
                    onPressed: busy
                        ? null
                        : () => guard(() => save(format, view)),
                    child: Text(format),
                  ),
                ),
              ),
          ],
        ),
        if (busy) const LinearProgressIndicator(),
        Center(child: hint('300 DPI  ·  CR80 portrait  ·  Print PDF at 100%')),
      ], gap: 12);
    },
  );
}

class _BatchCards extends StatefulWidget {
  final Book book;
  final List<RowData> students;
  const _BatchCards({required this.book, required this.students});
  @override
  State<_BatchCards> createState() => _BatchState();
}

class _BatchState extends State<_BatchCards> {
  final selected = <String>{};
  final filters = <String, String>{
    'program': '',
    'year_level': '',
    'section': '',
  };
  String q = '';
  bool busy = false;
  double progress = 0;
  Future<void> export(List<RowData> chosen, String format) async {
    if (busy || chosen.isEmpty) return;
    final valid = chosen.where(hasActiveCard).toList();
    if (valid.isEmpty) throw 'These cards have expired or been revoked.';
    final excluded = chosen.length - valid.length;
    final pdf = format == 'PDF';
    final details = [
      if (excluded > 0)
        'Skipping $excluded expired or revoked ${excluded == 1 ? "card" : "cards"}.',
      pdf
          ? 'Print A4 at actual size using the cut marks.'
          : 'This ZIP contains individual $format images.',
      'Keep the download private.',
    ];
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(
          'Export ${valid.length} student ID${valid.length == 1 ? "" : "s"}?',
        ),
        content: Text(details.join(' ')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Export'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted || widget.book.locked || busy) return;
    setState(() {
      busy = true;
      progress = 0;
    });
    try {
      // Issuing codes creates a server audit entry. Only request them after
      // confirmation, and stop if a refresh changed the approved batch.
      checkCardSelection(valid, widget.book.people);
      final ids = valid.map<String>((p) => p['id']).toList();
      final codes = await widget.book.cards(ids);
      if (!mounted || widget.book.locked) return;
      if (ids.any((id) => codes[id] == null)) {
        throw 'A card is no longer available. Refresh the class and retry.';
      }
      void tick(int n) {
        if (mounted) setState(() => progress = n / valid.length);
      }

      final bytes = pdf
          ? await cardsPdf(valid, codes, sheet: true, progress: tick)
          : await cardZip(valid, codes, jpg: format == 'JPG', progress: tick);
      if (!mounted || widget.book.locked) return;
      checkCardSelection(valid, widget.book.people);
      await download(
        pdf
            ? 'Attendify_cards_${today()}.pdf'
            : 'Attendify_cards_${format.toLowerCase()}_${today()}.zip',
        bytes,
        pdf ? 'application/pdf' : 'application/zip',
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = widget.students;
    final filtered = all
        .where(
          (p) =>
              filters.entries.every(
                (e) => e.value == '' || p[e.key] == e.value,
              ) &&
              '${p["name"]} ${p["number"]}'.toLowerCase().contains(q),
        )
        .toList();
    final chosen = all.where((p) => selected.contains(p['id'])).toList();
    return panel(
      stack([
        heading('${chosen.length} of ${all.length} selected'),
        hint(
          'Choose students below. Selections stay checked when you change a filter.',
        ),
        flow([
          for (final format in ['PDF', 'PNG', 'JPG'])
            action(
              format == 'PDF' ? 'Print A4 PDF' : '$format ZIP',
              format == 'PDF' ? 'printer' : 'download',
              chosen.isEmpty || busy
                  ? null
                  : () => guard(() => export(chosen, format)),
              primary: format == 'PDF',
            ),
        ]),
        if (busy)
          LinearProgressIndicator(value: progress == 0 ? null : progress),
        TextField(
          onChanged: (v) => setState(() => q = v.trim().toLowerCase()),
          decoration: InputDecoration(
            hintText: 'Find a name or ID',
            prefixIcon: Padding(
              padding: const EdgeInsets.all(12),
              child: glyph('search'),
            ),
          ),
        ),
        flow([
          for (final key in filters.keys)
            choice(
              labels[key]!,
              filters[key]!,
              {'': 'All', for (final p in all) p[key]: p[key]},
              (v) => setState(() => filters[key] = v),
              width: 180,
            ),
        ]),
        flow([
          TextButton(
            onPressed: () => setState(
              () => selected.addAll(filtered.map<String>((p) => p['id'])),
            ),
            child: Text('Select visible (${filtered.length})'),
          ),
          TextButton(
            onPressed: () => setState(
              () => selected.addAll(all.map<String>((p) => p['id'])),
            ),
            child: const Text('All active'),
          ),
          TextButton(
            onPressed: () => setState(selected.clear),
            child: const Text('Clear'),
          ),
        ]),
        if (filtered.isEmpty) hint('No students match these filters.'),
        for (final p in filtered)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(p['name']),
            subtitle: Text(p['number']),
            value: selected.contains(p['id']),
            onChanged: (v) => setState(() {
              if (v == true) {
                selected.add(p['id']);
              } else {
                selected.remove(p['id']);
              }
            }),
          ),
      ], gap: 10),
    );
  }
}
