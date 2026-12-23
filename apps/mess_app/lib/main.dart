import 'package:flutter/material.dart';
import 'package:mess_core/mess_core.dart';

import 'coming_soon_page.dart';
import 'watchman_page.dart';

void main() => runApp(const MessApp());

class MessApp extends StatelessWidget {
  const MessApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Hostel Mess',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: AuthGate(
        title: 'Hostel Mess',
        allowedRoles: const {'student', 'hostel_rep', 'mess_manager', 'watchman'},
        builder: (context, user) =>
            user.role == 'watchman' ? WatchmanPage(user: user) : ComingSoonPage(user: user),
      ),
    );
  }
}
