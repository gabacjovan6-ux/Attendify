import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';

import 'project.dart';

Future<Uint8List> driveSetup(
  Project project,
  String classId,
  String adminId,
) async {
  final uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  );
  if (!uuid.hasMatch(classId) || !uuid.hasMatch(adminId)) {
    throw 'Sign in and choose a valid class first.';
  }
  final archive = Archive();
  for (final file in [
    'Code.gs',
    'appsscript.json',
    'Instructions.txt',
    'Absences.gs',
    'mail-manifest.json',
  ]) {
    final template = await rootBundle.loadString('assets/drive/$file');
    final content = utf8.encode(
      template
          .replaceAll('__PROJECT__', project.url)
          .replaceAll('__PUBLIC_KEY__', project.key)
          .replaceAll('__CLASS_ID__', classId)
          .replaceAll('__ADMIN_ID__', adminId),
    );
    archive.addFile(ArchiveFile(file, content.length, content));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}
