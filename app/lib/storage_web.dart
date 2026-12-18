import 'package:web/web.dart' as web;

// Only public project settings and the notice persist for the live app.
Future<String?> readProject() async =>
    web.window.localStorage.getItem('attendify.project.v1');
Future<void> writeProject(String? value) async {
  if (value == null) {
    web.window.localStorage.removeItem('attendify.project.v1');
  } else {
    web.window.localStorage.setItem('attendify.project.v1', value);
  }
}

Future<String?> readSecret(String key) async =>
    web.window.sessionStorage.getItem(key);
Future<void> writeSecret(String key, String? value) async {
  if (value == null) {
    web.window.sessionStorage.removeItem(key);
  } else {
    web.window.sessionStorage.setItem(key, value);
  }
}

Future<String?> loadStore(String owner) async => owner == 'demo'
    ? web.window.localStorage.getItem('attendify.demo.v1')
    : null;
Future<void> saveStore(String owner, String data) async {
  if (owner == 'demo') {
    web.window.localStorage.setItem('attendify.demo.v1', data);
  }
}

Future<String?> readNotice() async =>
    web.window.localStorage.getItem('attendify.notice.v1');
Future<void> writeNotice(String value) async =>
    web.window.localStorage.setItem('attendify.notice.v1', value);
