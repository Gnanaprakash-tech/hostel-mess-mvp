import 'dart:convert';

import 'package:http/http.dart' as http_pkg;

import 'auth_service.dart';

class DataException implements Exception {
  DataException(this.status, this.message);
  final int status;
  final String message;
  @override
  String toString() => message;
}

/// Reads and writes tables through OUR server (/api/data/<table>).
/// The server adds the user's token and talks to Neon; the browser never does.
class DataClient {
  DataClient._();
  static final DataClient instance = DataClient._();
  final _a = AuthService.instance;
  static const _json = {'Content-Type': 'application/json', 'Accept': 'application/json'};

  Never _fail(http_pkg.Response r) {
    var msg = 'Server error (${r.statusCode})';
    try {
      final j = jsonDecode(r.body);
      if (j is Map && j['message'] != null) msg = j['message'].toString();
    } catch (_) {}
    throw DataException(r.statusCode, msg);
  }

  /// Example: select('inout_log', query: {'hostel_id': 'eq.H1', 'order': 'log_time.asc'})
  Future<List<Map<String, dynamic>>> select(String table, {Map<String, String>? query}) async {
    final r = await _a.http.get(_a.api('/api/data/$table', {'select': '*', ...?query}), headers: _json);
    if (r.statusCode != 200) _fail(r);
    return (jsonDecode(r.body) as List).cast<Map<String, dynamic>>();
  }

  Future<void> insert(String table, Map<String, dynamic> row) async {
    final r = await _a.http.post(_a.api('/api/data/$table'), headers: _json, body: jsonEncode(row));
    if (r.statusCode < 200 || r.statusCode >= 300) _fail(r);
  }

  Future<void> update(String table, Map<String, String> filter, Map<String, dynamic> values) async {
    final r = await _a.http.patch(_a.api('/api/data/$table', filter), headers: _json, body: jsonEncode(values));
    if (r.statusCode < 200 || r.statusCode >= 300) _fail(r);
  }
}
