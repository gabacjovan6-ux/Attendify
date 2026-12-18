part of 'main.dart';

const _blue = Color(0xff215dda);

extension _Phone on _Desk {
  Widget phoneHeader() => Material(
    color: Theme.of(context).colorScheme.surface,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(18, 7, 8, 7),
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(fit: BoxFit.scaleDown, child: brand()),
            ),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => go(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 3),
              child: chip(
                b.demo
                    ? 'Demo'
                    : b.conflict
                    ? 'Review'
                    : b.queue.isNotEmpty
                    ? '${b.queue.length} pending'
                    : b.online
                    ? 'Synced'
                    : 'Offline',
                b.demo
                    ? powder
                    : b.online && !b.conflict
                    ? green
                    : butter,
              ),
            ),
          ),
          const SizedBox(width: 5),
          PopupMenuButton<int>(
            tooltip: 'All pages',
            position: PopupMenuPosition.under,
            icon: glyph('menu', size: 23),
            onSelected: (i) => go(i),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            itemBuilder: (_) => [
              for (final (i, name) in names.indexed)
                PopupMenuItem<int>(
                  value: i,
                  child: Row(
                    children: [
                      glyph(icons[i], size: 19),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Text(
                          name,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: i == index
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget phoneNavigation() => DecoratedBox(
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      border: Border(top: BorderSide(color: Theme.of(context).dividerColor)),
      boxShadow: const [
        BoxShadow(
          color: Color(0x08182c54),
          blurRadius: 18,
          offset: Offset(0, -4),
        ),
      ],
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 7, 4, 6),
        child: Row(
          children: [
            for (final i in [0, 1, 3, 2, 6])
              Expanded(
                child: Semantics(
                  selected: index == i,
                  button: true,
                  child: InkWell(
                    onTap: () => i == 3 ? scanShortcut() : go(i),
                    borderRadius: BorderRadius.circular(18),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 175),
                          height: 34,
                          width: 51,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            color: i == 3
                                ? _blue
                                : index == i
                                ? powder
                                : null,
                          ),
                          child: Center(
                            child: glyph(
                              i == 3 ? 'scan-line' : icons[i],
                              size: i == 3 ? 24 : 21,
                              color: i == 3
                                  ? Colors.white
                                  : index == i
                                  ? _blue
                                  : Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                            ),
                          ),
                        ),
                        const SizedBox(height: 3),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            i == 0
                                ? 'Home'
                                : i == 3
                                ? 'Scan'
                                : names[i],
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: i == index || i == 3
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: i == index || i == 3
                                  ? (Theme.of(context).brightness ==
                                            Brightness.dark
                                        ? soft
                                        : _blue)
                                  : null,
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
      ),
    ),
  );

  Widget phoneHome(List<RowData> list, RowData? current) {
    final nowLocal = manila(now());
    final day = DateFormat('EEEE, MMMM d').format(nowLocal);
    final profile = b.settings['profile']
        .toString()
        .trim()
        .split(RegExp(r'\s+'))
        .first;
    final live =
        current ?? b.meetings.where((m) => m['status'] == 'Open').firstOrNull;
    final session = live == null ? null : b.subject(live['subject_id']);
    final stats = live == null ? null : tally([live], live: true);
    final schedule = list.where((m) => m['id'] != live?['id']).toList();
    final active = b.people.where((p) => !p['archived']).length;
    final subjects = b.subjects.where((p) => !p['archived']).length;
    final scheme = Theme.of(context).colorScheme;
    Widget shortcut(String icon, Color bg, String label, VoidCallback tap) =>
        Expanded(
          child: Material(
            color: scheme.surface,
            shape: RoundedRectangleBorder(
              side: BorderSide(color: Theme.of(context).dividerColor),
              borderRadius: BorderRadius.circular(17),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: tap,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 13,
                  horizontal: 3,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    square(icon, bg),
                    const SizedBox(height: 8),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
    return stack([
      Row(
        children: [
          Expanded(
            child: stack([
              Text(
                day,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              Text(
                'Hello, $profile',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 27,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1,
                ),
              ),
            ], gap: 3),
          ),
          IconButton(
            tooltip: 'Administrator settings',
            onPressed: () => go(7),
            icon: CircleAvatar(
              backgroundColor: purple,
              child: glyph('circle-user', color: deep, size: 24),
            ),
          ),
        ],
      ),
      Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: powder,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Stack(
          children: [
            Positioned(
              right: -45,
              top: -87,
              child: Container(
                height: 235,
                width: 235,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0x557eb5fb),
                ),
              ),
            ),
            Positioned(
              right: 14,
              top: 18,
              child: SvgPicture.asset('assets/books.svg', width: 82),
            ),
            Padding(
              padding: const EdgeInsets.all(18),
              child: DefaultTextStyle.merge(
                style: const TextStyle(color: ink),
                child: stack([
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: live == null
                                  ? _blue
                                  : const Color(0xff169365),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 7),
                          Text(
                            live == null ? 'Attendance' : 'Live session',
                            style: const TextStyle(
                              color: deep,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 64),
                    child: heading(session?['name'] ?? 'Start a class', 23),
                  ),
                  if (live != null) ...[
                    Text(
                      '${live["day"] == today() ? session!["code"] : live["day"]}   ·   ${clock(live["start_at"])} – ${clock(live["end_at"])}',
                      style: const TextStyle(
                        color: deep,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${stats!.attended} of ${stats.total} attended',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        Text(
                          '${stats.waiting} left',
                          style: const TextStyle(
                            color: deep,
                            fontWeight: FontWeight.w500,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                    LinearProgressIndicator(
                      value: stats.total == 0
                          ? 0
                          : stats.attended / stats.total,
                      minHeight: 8,
                      borderRadius: BorderRadius.circular(15),
                      backgroundColor: Colors.white,
                      color: _blue,
                    ),
                  ] else
                    hint(
                      active == 0
                          ? 'Register your students to get started.'
                          : subjects == 0
                          ? 'Create a subject and enroll your students.'
                          : 'Choose a subject to take attendance.',
                    ),
                  const SizedBox(height: 1),
                  if (live == null)
                    action(
                      active == 0
                          ? 'Add student'
                          : subjects == 0
                          ? 'Add subject'
                          : 'New session',
                      'plus',
                      () => guard(
                        () => active == 0
                            ? editPerson()
                            : subjects == 0
                            ? editSubject()
                            : newMeeting(),
                      ),
                      primary: true,
                    )
                  else
                    Row(
                      children: [
                        Expanded(
                          flex: 6,
                          child: FilledButton(
                            onPressed: () => scanner(live),
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                              ),
                              backgroundColor: _blue,
                              foregroundColor: Colors.white,
                              minimumSize: const Size(0, 49),
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  glyph(
                                    'scan-line',
                                    color: Colors.white,
                                    size: 19,
                                  ),
                                  const SizedBox(width: 8),
                                  const Text(
                                    'Scan QR code',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          flex: 5,
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: deep,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                              ),
                              minimumSize: const Size(0, 49),
                            ),
                            onPressed: () => go(3, meeting: live['id']),
                            child: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'View roster',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                ], gap: 11),
              ),
            ),
          ],
        ),
      ),
      Row(
        children: [
          shortcut(
            'calendar-clock',
            purple,
            'New session',
            () => guard(() => newMeeting()),
          ),
          const SizedBox(width: 9),
          shortcut('qr-code', powder, 'ID cards', () => go(4)),
          const SizedBox(width: 9),
          shortcut('chart-no-axes-combined', green, 'Analytics', () => go(5)),
        ],
      ),
      stack([
        Row(
          children: [
            Expanded(child: heading('Today’s schedule', 19)),
            TextButton(onPressed: () => go(3), child: const Text('View all')),
          ],
        ),
        if (schedule.isEmpty)
          panel(
            hint(
              live == null
                  ? 'No sessions scheduled today.'
                  : 'No other sessions today.',
            ),
          ),
        for (final item in schedule)
          Material(
            color: scheme.surface,
            shape: RoundedRectangleBorder(
              side: BorderSide(color: Theme.of(context).dividerColor),
              borderRadius: BorderRadius.circular(17),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => go(3, meeting: item['id']),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    square(
                      'book-open',
                      item['status'] == 'Closed' ? green : purple,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: stack([
                        Text(
                          b.subject(item['subject_id'])['name'],
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '${clock(item["start_at"])}   ·   ${item["status"]}',
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 12.5,
                          ),
                        ),
                      ], gap: 4),
                    ),
                    glyph('chevron-right', size: 18),
                  ],
                ),
              ),
            ),
          ),
      ], gap: 8),
      panel(
        stack([
          heading('Your class'),
          Text(
            '${b.settings["program"]} ${b.settings["year_level"]}-${b.settings["section"]}   ·   $active students   ·   $subjects subjects',
          ),
          action('View activity', 'history', () => go(9)),
        ]),
      ),
    ], gap: 16);
  }
}
