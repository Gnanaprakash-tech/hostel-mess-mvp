import 'package:flutter/material.dart';
import 'package:mess_core/mess_core.dart';

/// Placeholder for the pages built in the next steps (student, rep, mess manager).
class ComingSoonPage extends StatelessWidget {
  const ComingSoonPage({super.key, required this.user});
  final AppUser user;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Hostel Mess'), actions: [
        TextButton(onPressed: Session.instance.signOut, child: const Text('Sign out')),
      ]),
      body: Center(
        child: Text('Hello ${user.name} (${user.role}).\nYour page is coming in the next step.', textAlign: TextAlign.center),
      ),
    );
  }
}
