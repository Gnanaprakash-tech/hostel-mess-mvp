import 'package:flutter/material.dart';
import 'package:mess_core/mess_core.dart';

void main() => runApp(const AdminApp());

class AdminApp extends StatelessWidget {
  const AdminApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Hostel Mess Admin',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: AuthGate(
        title: 'Hostel Mess Admin',
        allowedRoles: const {'admin'},
        builder: (context, user) => AdminHome(user: user),
      ),
    );
  }
}

/// Step 1: proves the admin panel is connected to the same database.
/// Users, holidays, events, reports and export come in the next steps.
class AdminHome extends StatefulWidget {
  const AdminHome({super.key, required this.user});
  final AppUser user;
  @override
  State<AdminHome> createState() => _AdminHomeState();
}

class _AdminHomeState extends State<AdminHome> {
  String _result = 'Press the button to read the hostel table.';

  Future<void> _check() async {
    try {
      final rows = await DataClient.instance.select('hostel', query: {'order': 'hostel_id.asc'});
      setState(() => _result = rows.map((h) => '${h['hostel_id']}: ${h['name']} (${h['type']}), capacity ${h['total_capacity']}').join('\n'));
    } on DataException catch (e) {
      setState(() => _result = 'Error: ${e.message}');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Admin: ${widget.user.name}'), actions: [
        TextButton(onPressed: Session.instance.signOut, child: const Text('Sign out')),
      ]),
      body: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          FilledButton(onPressed: _check, child: const Text('Check database connection')),
          const SizedBox(height: 16),
          SelectableText(_result, textAlign: TextAlign.center),
        ]),
      ),
    );
  }
}
