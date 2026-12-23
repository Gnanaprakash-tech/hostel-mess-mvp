import 'package:flutter/foundation.dart';

import 'auth_service.dart';
import 'data_client.dart';

class AppUser {
  AppUser({required this.userId, required this.name, required this.role, this.hostelId, this.yearOfStudy});
  final int userId;
  final String name;
  final String role; // student, hostel_rep, mess_manager, watchman, admin
  final String? hostelId;
  final int? yearOfStudy;

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
        userId: j['user_id'] as int,
        name: j['name'] as String,
        role: j['role'] as String,
        hostelId: j['hostel_id'] as String?,
        yearOfStudy: j['year_of_study'] as int?,
      );
}

/// Who is signed in. Both apps listen to this.
class Session extends ChangeNotifier {
  Session._();
  static final Session instance = Session._();

  AppUser? user;
  bool restoring = true;
  List<String> lastLog = [];

  Future<void> restore() async {
    try {
      if (await AuthService.instance.tryRestore()) await _loadProfile();
    } catch (_) {
      user = null;
    }
    restoring = false;
    notifyListeners();
  }

  /// Returns an error message, or null when signed in.
  Future<String?> signIn(String loginId, String password) async {
    final res = await AuthService.instance.signIn(loginId, password);
    lastLog = res.log;
    if (!res.ok) return res.message;
    try {
      await _loadProfile();
    } catch (e) {
      lastLog.add('profile error: $e');
      await AuthService.instance.signOut();
      return 'Signed in, but your profile could not be read: $e';
    }
    if (user == null) {
      await AuthService.instance.signOut();
      return 'Your login works, but your role is not set up yet. Ask the admin.';
    }
    notifyListeners();
    return null;
  }

  Future<void> signOut() async {
    await AuthService.instance.signOut();
    user = null;
    notifyListeners();
  }

  Future<void> _loadProfile() async {
    final id = AuthService.instance.userId;
    if (id == null) {
      user = null;
      return;
    }
    final rows = await DataClient.instance.select('user_account', query: {'auth_user_id': 'eq.$id', 'limit': '1'});
    user = rows.isEmpty ? null : AppUser.fromJson(rows.first);
  }
}
