import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

const androidCallback = 'org.attendify.attendify://login/callback';

String loginEmail(String input) {
  final value = input.trim().toLowerCase();
  if (RegExp(r'^[a-z0-9.]+$').hasMatch(value) &&
      value.contains(RegExp('[a-z0-9]'))) {
    return '$value@gmail.com';
  }
  if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value)) {
    throw 'Enter your registered Gmail username or full email address.';
  }
  return value;
}

bool oauthCallback(Uri uri, {required bool web, Uri? base}) {
  final source = base ?? Uri.base;
  final allowed = web
      ? (uri.scheme == 'http' || uri.scheme == 'https') &&
            uri.userInfo.isEmpty &&
            uri.origin == source.origin &&
            uri.path == source.path
      : uri.scheme == 'org.attendify.attendify' &&
            uri.host == 'login' &&
            uri.path == '/callback' &&
            !uri.hasPort &&
            uri.userInfo.isEmpty;
  return allowed &&
      ['code', 'error', 'error_code'].any(uri.queryParameters.containsKey);
}

class Project {
  final String url, key;
  String get ref => Uri.parse(url).host.split('.').first;
  const Project._(this.url, this.key);

  factory Project(String input, String publishable) {
    final url = input.trim().toLowerCase().replaceFirst(RegExp(r'/$'), '');
    final key = publishable.trim();
    if (!RegExp(r'^https://[a-z0-9][a-z0-9-]{2,62}\.supabase\.co$')
        .hasMatch(url)) {
      throw 'Use the HTTPS Project URL from Supabase, without any extra path.';
    }
    if (!RegExp(r'^sb_publishable_[A-Za-z0-9_-]{12,256}$').hasMatch(key)) {
      throw 'Only the public sb_publishable_ key belongs here. Keep secret keys private.';
    }
    return Project._(url, key);
  }

  factory Project.decode(String input) {
    final data = jsonDecode(input);
    return Project(data['url'], data['key']);
  }
  String encode() => jsonEncode({'url': url, 'key': key});

  // Check the public settings without collecting any account credentials.
  Future<bool> verify({http.Client? client}) async {
    final transport = client ?? http.Client();
    try {
      final result = await transport
          .get(Uri.parse('$url/auth/v1/settings'), headers: {'apikey': key})
          .timeout(const Duration(seconds: 15));
      if (result.statusCode == 401 || result.statusCode == 403) {
        throw 'The project rejected this key. Copy the publishable key from the same project.';
      }
      final providers = result.statusCode == 200
          ? jsonDecode(result.body)['external']
          : null;
      if (providers is! Map) {
        throw 'Project unavailable. Check the URL and project status.';
      }
      return providers['google'] == true;
    } on String {
      rethrow;
    } catch (_) {
      throw 'Cannot reach Supabase. Check the connection and project URL.';
    } finally {
      if (client == null) transport.close();
    }
  }
}
