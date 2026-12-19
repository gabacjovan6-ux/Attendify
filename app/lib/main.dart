import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:intl/intl.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'package:image/image.dart' as im;

import 'domain.dart';
import 'repository.dart';
import 'exports.dart';
import 'vault.dart';
import 'storage_native.dart' if (dart.library.js_interop) 'storage_web.dart';
export 'id_card.dart' show cardImage;
part 'launch.dart';
part 'workspace.dart';
part 'mobile.dart';
part 'registry.dart';
part 'attendance.dart';
part 'insights.dart';

const deep = Color(0xff365777),
    ink = Color(0xff263445),
    powder = Color(0xffdcebfa),
    soft = Color(0xffa9c9e8),
    muted = Color(0xff6f9fcb),
    green = Color(0xffddf1e7),
    peach = Color(0xfff9e8d5),
    purple = Color(0xfff0eaf8),
    butter = Color(0xfffff2cc),
    line = Color(0xffe5eaf0),
    slate = Color(0xff64748b),
    cloudWhite = Color(0xfff8fafc);
const tones = [powder, purple, green, peach, butter];
const icons = [
  'layout-dashboard',
  'users',
  'book-open',
  'clipboard-check',
  'qr-code',
  'chart-no-axes-combined',
  'file-spreadsheet',
  'settings',
  'database',
  'history',
];
const names = [
  'Dashboard',
  'Students',
  'Subjects',
  'Attendance sessions',
  'QR generator',
  'Analytics',
  'Reports',
  'Settings',
  'Local data',
  'Activity history',
];
const subIcons = ['database', 'network', 'globe', 'braces', 'layers'];
final messenger = GlobalKey<ScaffoldMessengerState>();
void say(String text) {
  messenger.currentState
    ?..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));
}

Future<void> guard(Future<void> Function() f) async {
  try {
    await f();
  } catch (e) {
    say(message(e));
  }
}

Widget glyph(String name, {double size = 20, Color? color}) => Builder(
  builder: (c) => SvgPicture.asset(
    'assets/icons/$name.svg',
    width: size,
    height: size,
    colorFilter: ColorFilter.mode(
      color ?? Theme.of(c).colorScheme.primary,
      BlendMode.srcIn,
    ),
  ),
);
Widget brand() => Row(
  mainAxisSize: MainAxisSize.min,
  children: [
    Image.asset(
      'assets/brand.png',
      width: 32,
      height: 32,
      excludeFromSemantics: true,
    ),
    const SizedBox(width: 10),
    const Text(
      'attendify.',
      style: TextStyle(
        fontSize: 22,
        letterSpacing: -.8,
        fontWeight: FontWeight.w800,
      ),
    ),
  ],
);
Widget chip(String text, [Color color = powder]) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
  decoration: BoxDecoration(
    color: color,
    borderRadius: BorderRadius.circular(22),
  ),
  child: Text(
    text,
    style: const TextStyle(
      color: ink,
      fontWeight: FontWeight.w600,
      fontSize: 12.5,
    ),
  ),
);
Widget badge(String text) => chip(text, switch (text) {
  'Open' || 'Present' => green,
  'Absent' || 'Archived' => peach,
  'Excused' => purple,
  'Late' => butter,
  'Unscanned' || 'Closed' => line,
  _ => powder,
});
Widget action(
  String label,
  String icon,
  VoidCallback? tap, {
  bool primary = false,
}) => primary
    ? FilledButton.icon(
        onPressed: tap,
        icon: glyph(icon, color: Colors.white, size: 18),
        label: Text(label),
      )
    : OutlinedButton.icon(
        onPressed: tap,
        icon: glyph(icon, size: 18),
        label: Text(label),
      );
Widget tool(String name, String label, VoidCallback? tap) =>
    IconButton(tooltip: label, onPressed: tap, icon: glyph(name));
Widget flow(List<Widget> children) => Wrap(
  spacing: 10,
  runSpacing: 10,
  crossAxisAlignment: WrapCrossAlignment.center,
  children: children,
);
Widget stack(List<Widget> children, {double gap = 15}) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    for (final (i, w) in children.indexed) ...[
      if (i > 0) SizedBox(height: gap),
      w,
    ],
  ],
);
Widget heading(String text, [double size = 18]) => Text(
  text,
  style: TextStyle(
    fontSize: size,
    fontWeight: FontWeight.w700,
    letterSpacing: -.45,
  ),
);
Widget hint(String t) =>
    Text(t, style: const TextStyle(fontSize: 13.5, height: 1.45));
Widget panel(Widget child, {Color? color, double pad = 20}) => Builder(
  builder: (c) => Container(
    padding: EdgeInsets.all(
      MediaQuery.sizeOf(c).width < 540 ? math.min(pad, 16.0) : pad,
    ),
    decoration: BoxDecoration(
      color: color ?? Theme.of(c).colorScheme.surface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Theme.of(c).dividerColor),
      boxShadow: const [
        BoxShadow(
          blurRadius: 12,
          offset: Offset(0, 3),
          color: Color(0x05263445),
        ),
      ],
    ),
    child: Material(
      type: MaterialType.transparency,
      textStyle: DefaultTextStyle.of(c).style,
      child: child,
    ),
  ),
);
Widget square(String icon, [Color color = powder]) => Container(
  width: 43,
  height: 43,
  decoration: BoxDecoration(
    color: color,
    borderRadius: BorderRadius.circular(12),
  ),
  child: Center(child: glyph(icon, color: deep)),
);
Widget split(Widget left, Widget right) => LayoutBuilder(
  builder: (_, b) => b.maxWidth < 820
      ? stack([left, right])
      : Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 3, child: left),
            const SizedBox(width: 18),
            Expanded(flex: 2, child: right),
          ],
        ),
);
Widget choice(
  String label,
  String value,
  Map<String, String> options,
  ValueChanged<String> changed, {
  double width = 225,
}) => Builder(
  builder: (c) {
    final small = MediaQuery.sizeOf(c).width < 620;
    final mutedText = Theme.of(c).colorScheme.onSurfaceVariant;
    return SizedBox(
      width: small ? double.infinity : width,
      child: Material(
        color: Theme.of(c).colorScheme.surface,
        shape: RoundedRectangleBorder(
          side: BorderSide(
            color: Theme.of(c).brightness == Brightness.dark
                ? slate
                : const Color(0xffd5dfec),
          ),
          borderRadius: BorderRadius.circular(14),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: options.isEmpty
              ? null
              : () async {
                  final list = _Options(
                    label: label,
                    selected: value,
                    options: options,
                  );
                  final v = small
                      ? await showModalBottomSheet<String>(
                          context: c,
                          isScrollControlled: true,
                          useSafeArea: true,
                          showDragHandle: true,
                          builder: (_) => list,
                        )
                      : await showDialog<String>(
                          context: c,
                          builder: (_) =>
                              Dialog(child: SizedBox(width: 470, child: list)),
                        );
                  if (v != null && c.mounted) changed(v);
                },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(
              children: [
                Expanded(
                  child: stack([
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: mutedText,
                      ),
                    ),
                    Text(
                      options[value] ?? 'Choose ${label.toLowerCase()}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                      ),
                    ),
                  ], gap: 3),
                ),
                const SizedBox(width: 6),
                glyph('chevron-down', size: 18),
              ],
            ),
          ),
        ),
      ),
    );
  },
);

class _Options extends StatefulWidget {
  final String label, selected;
  final Map<String, String> options;
  const _Options({
    required this.label,
    required this.selected,
    required this.options,
  });
  @override
  State<_Options> createState() => _OptionsState();
}

class _OptionsState extends State<_Options> {
  String q = '';
  @override
  Widget build(BuildContext context) {
    final list = widget.options.entries
        .where((e) => e.value.toLowerCase().contains(q))
        .toList();
    final screen = MediaQuery.of(context);
    return AnimatedPadding(
      duration: const Duration(milliseconds: 140),
      padding: EdgeInsets.only(bottom: screen.viewInsets.bottom),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: screen.size.height * .72),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(child: heading(widget.label, 20)),
                    tool('x', 'Close', () => Navigator.pop(context)),
                  ],
                ),
                if (widget.options.length > 6)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: TextField(
                      decoration: InputDecoration(
                        hintText: 'Search ${widget.label.toLowerCase()}',
                        prefixIcon: Padding(
                          padding: const EdgeInsets.all(12),
                          child: glyph('search'),
                        ),
                      ),
                      onChanged: (v) =>
                          setState(() => q = v.toLowerCase().trim()),
                    ),
                  ),
                if (list.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text('No matches. Try a different search.'),
                  ),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: list.length,
                    itemBuilder: (c, i) {
                      final e = list[i];
                      final selected = widget.selected == e.key;
                      return ListTile(
                        selected: selected,
                        selectedTileColor: powder,
                        selectedColor: deep,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        title: Text(
                          e.value,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                        trailing: selected ? glyph('check', color: deep) : null,
                        onTap: () => Navigator.pop(c, e.key),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  for (final name in ['Inter', 'Lucide', 'Lato']) {
    LicenseRegistry.addLicense(() async* {
      yield LicenseEntryWithLineBreaks([
        name,
      ], await rootBundle.loadString('assets/notices/$name.txt'));
    });
  }
  runApp(const Attendify());
}

class Attendify extends StatefulWidget {
  const Attendify({super.key});
  @override
  State<Attendify> createState() => _AttendifyState();
}

class _AttendifyState extends State<Attendify> {
  bool dark = false;
  @override
  void initState() {
    super.initState();
    readSecret('theme').catchError((_) => null).then((v) {
      if (mounted) setState(() => dark = v == 'dark');
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(
      seedColor: deep,
      brightness: dark ? Brightness.dark : Brightness.light,
    ).copyWith(primary: dark ? soft : deep, surface: dark ? ink : Colors.white);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
    );
    return MaterialApp(
      title: 'attendify.',
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: messenger,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        fontFamily: 'Inter',
        scaffoldBackgroundColor: dark ? const Color(0xff192635) : cloudWhite,
        dividerColor: dark ? deep : line,
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xff215dda),
            foregroundColor: Colors.white,
            minimumSize: const Size(40, 48),
            shape: shape,
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(40, 48),
            shape: shape,
            side: const BorderSide(color: soft),
          ),
        ),
        inputDecorationTheme: InputDecorationThemeData(
          isDense: true,
          contentPadding: const EdgeInsets.all(15),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(11)),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(11),
            borderSide: BorderSide(
              color: dark ? slate : const Color(0xffcdd9e6),
            ),
          ),
        ),
      ),
      home: LaunchFlow(
        toggle: () {
          setState(() => dark = !dark);
          writeSecret('theme', dark ? 'dark' : 'light');
        },
      ),
    );
  }
}
