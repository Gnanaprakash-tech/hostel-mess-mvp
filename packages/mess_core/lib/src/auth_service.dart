import 'dart:convert';

import 'package:http/browser_client.dart';

import 'config.dart';

class SignInResult {
  SignInResult(this.ok, this.message, this.log);
  final bool ok;
  final String message;
  final List<String> log;
}

/// Login through our own server (/api/login). The session lives in a secure
/// cookie that JavaScript cannot read. Web only (PWA).
class AuthService {
  AuthService._();
  static final AuthService instance = AuthService._();

  /// One browser client for everything; it sends the secure cookie automatically.
  final BrowserClient http = BrowserClient()..withCredentials = true;
  String? userId;

  Uri api(String path, [Map<String, String>? query]) =>
      Uri.base.resolve('${AppConfig.apiBase}$path').replace(queryParameters: query);

  Future<SignInResult> signIn(String loginId, String password) async {
    final log = <String>[];
    try {
      final r = await http.post(api('/api/login'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'loginId': loginId, 'password': password}));
      log.add('login: HTTP ${r.statusCode}');
      if (r.statusCode == 200) {
        userId = (jsonDecode(r.body) as Map)['sub'] as String?;
        return SignInResult(true, 'OK', log);
      }
      String msg = 'Login failed (code ${r.statusCode}).';
      try {
        msg = (jsonDecode(r.body) as Map)['message'].toString();
      } catch (_) {}
      return SignInResult(false, msg, log);
    } catch (e) {
      log.add('error: $e');
      return SignInResult(false, 'Cannot reach the server.', log);
    }
  }

  Future<bool> tryRestore() async {
    try {
      final r = await http.get(api('/api/session'));
      if (r.statusCode != 200) return false;
      userId = (jsonDecode(r.body) as Map)['sub'] as String?;
      return userId != null;
    } catch (_) {
      return false;
    }
  }

  Future<void> signOut() async {
    try {
      await http.post(api('/api/logout'), headers: {'Content-Type': 'application/json'}, body: '{}');
    } catch (_) {}
    userId = null;
  }
}
