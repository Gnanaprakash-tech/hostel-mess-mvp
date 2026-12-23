import 'package:flutter/material.dart';

import 'config.dart';
import 'session.dart';

/// Shows the login page, or the app (builder) once signed in with an allowed role.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key, required this.title, required this.allowedRoles, required this.builder});
  final String title;
  final Set<String> allowedRoles;
  final Widget Function(BuildContext context, AppUser user) builder;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  @override
  void initState() {
    super.initState();
    if (AppConfig.isConfigured) Session.instance.restore();
  }

  @override
  Widget build(BuildContext context) {
    if (!AppConfig.isConfigured) return const _SetupNeeded();
    return ListenableBuilder(
      listenable: Session.instance,
      builder: (context, _) {
        final s = Session.instance;
        if (s.restoring) return const Scaffold(body: Center(child: CircularProgressIndicator()));
        final u = s.user;
        if (u == null) return LoginPage(title: widget.title);
        if (!widget.allowedRoles.contains(u.role)) return _WrongApp(user: u);
        return widget.builder(context, u);
      },
    );
  }
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, required this.title});
  final String title;
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _id = TextEditingController();
  final _pw = TextEditingController();
  bool _busy = false;
  String? _error;
  bool _details = false;

  Future<void> _submit() async {
    if (_id.text.trim().isEmpty || _pw.text.isEmpty) {
      setState(() => _error = 'Enter your login ID and password.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await Session.instance.signIn(_id.text, _pw.text);
    if (mounted) {
      setState(() {
        _busy = false;
        _error = err;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(widget.title, style: Theme.of(context).textTheme.headlineMedium, textAlign: TextAlign.center),
                const SizedBox(height: 24),
                TextField(controller: _id, decoration: const InputDecoration(labelText: 'Login ID (roll number or username)')),
                const SizedBox(height: 16),
                TextField(
                  controller: _pw,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Password'),
                  onSubmitted: (_) => _submit(),
                ),
                const SizedBox(height: 16),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  ),
                FilledButton(
                  onPressed: _busy ? null : _submit,
                  child: _busy
                      ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Text('Sign in'),
                ),
                if (Session.instance.lastLog.isNotEmpty) ...[
                  TextButton(onPressed: () => setState(() => _details = !_details), child: Text(_details ? 'Hide details' : 'Show details')),
                  if (_details) SelectableText(Session.instance.lastLog.join('\n'), style: const TextStyle(fontSize: 12)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SetupNeeded extends StatelessWidget {
  const _SetupNeeded();
  @override
  Widget build(BuildContext context) => const Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Setup needed.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
}

class _WrongApp extends StatelessWidget {
  const _WrongApp({required this.user});
  final AppUser user;
  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('Hello ${user.name}. Your account (${user.role}) cannot open this app.', textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(onPressed: Session.instance.signOut, child: const Text('Sign out')),
            ]),
          ),
        ),
      );
}
