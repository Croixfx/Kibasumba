import 'package:flutter/material.dart';

import '../api_client.dart';
import '../auth_storage.dart';
import '../models/dev_user.dart';
import '../widgets/auth_shell.dart';
import 'otp_entry_screen.dart';
import 'pregnancy_gate.dart';

/// First screen of the app. One screen, two tabs:
///  - Injira: phone number + password, then the dashboard.
///  - Fungura konti: phone number + password (twice), then the SMS code on the
///    next screen, then the dashboard.
/// Shown when a staff account tries to use the mothers' app.
const kWrongLoginMessage =
    "Numero cyangwa ijambo ry'ibanga si byo. Ongera ugerageze.";

const kMothersOnlyNotice =
    "Iyi porogaramu ni iy'ababyeyi gusa. Abakozi bakoreshe urubuga rw'abakozi.";

class LoginScreen extends StatefulWidget {
  /// A message to show on arrival, e.g. why the user was signed out.
  final String? notice;

  const LoginScreen({super.key, this.notice});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  final _passwordFocus = FocusNode();
  bool _signUp = false;
  // On by default, which matches how the app always behaved: stay signed in.
  bool _remember = true;
  bool _isLoading = false;
  late String? _errorMessage = widget.notice;

  // Test users, offered only by a development backend (empty otherwise).
  late final Future<List<DevUser>> _devUsers = ApiClient.getDevUsers();

  @override
  void dispose() {
    _phoneController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  void _selectTab(int index) {
    setState(() {
      _signUp = index == 1;
      _errorMessage = null;
      _passwordController.clear();
      _confirmController.clear();
    });
  }

  Future<void> _submit() => _signUp ? _requestCode() : _logIn();

  Future<void> _logIn() => _signIn(
    () => ApiClient.login(
      _phoneController.text.trim(),
      _passwordController.text,
    ),
    remember: _remember,
  );

  /// Sign-up step 1: nothing is saved yet. The password is held on the code
  /// screen and only sent together with the code.
  Future<void> _requestCode() async {
    final phoneNumber = _phoneController.text.trim();
    final password = _passwordController.text;
    if (password.length < 6) {
      setState(() {
        _errorMessage =
            "Ijambo ry'ibanga rigomba kuba rifite byibura inyuguti 6";
      });
      return;
    }
    if (password != _confirmController.text) {
      setState(() => _errorMessage = "Amagambo y'ibanga ntahuye");
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      await ApiClient.requestOtp(phoneNumber);
      if (!mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) =>
              OtpEntryScreen(phoneNumber: phoneNumber, password: password),
        ),
      );
    } on ApiException catch (e) {
      setState(() => _errorMessage = e.message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _signIn(
    Future<Map<String, dynamic>> Function() request, {
    bool remember = true,
  }) async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final result = await request();
      // This app is for mothers. A staff account is told so, and nothing is
      // saved, so it can never be taken to a staff screen.
      final role = result['role'];
      if (role != null && role != 'woman') {
        setState(() => _errorMessage = kMothersOnlyNotice);
        return;
      }
      await AuthStorage.saveSession(
        result['token'] as String,
        result['phone_number'] as String,
        remember: remember,
      );
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const PregnancyGate()),
        (route) => false,
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      final wrongLogin = e.statusCode == 401;
      setState(() {
        _errorMessage = wrongLogin ? kWrongLoginMessage : e.message;
        // Leave the phone number, but start the password afresh: otherwise
        // the next attempt is the wrong password plus what was just typed.
        if (wrongLogin) _passwordController.clear();
      });
      if (wrongLogin) _passwordFocus.requestFocus();
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// "Test users" links for development. Shows nothing unless the backend
  /// offers them, so a production backend never displays this.
  Widget _devLogins() {
    return FutureBuilder<List<DevUser>>(
      future: _devUsers,
      builder: (context, snapshot) {
        // This app is for mothers; staff test users live in the web portal.
        final users = [
          for (final user in snapshot.data ?? const <DevUser>[])
            if (user.role == 'woman') user,
        ];
        if (users.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 32),
            const Divider(color: Colors.white24),
            const Text(
              'Test users (development only)',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white54),
            ),
            for (final user in users)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white38),
                  ),
                  onPressed: _isLoading
                      ? null
                      : () => _signIn(() => ApiClient.devLogin(user.key)),
                  child: Text('${user.label} · ${user.phoneNumber}'),
                ),
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return AuthShell(
      // The login tab is the floating card with "remember me" below it; the
      // sign-up tab runs to the bottom. The shell animates between the two.
      floating: !_signUp,
      footer: RememberMe(
        value: _remember,
        onChanged: (value) => setState(() => _remember = value),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AuthInset(
            child: AuthTabs(
              labels: const ['Injira', 'Fungura konti'],
              selected: _signUp ? 1 : 0,
              onChanged: _isLoading ? (_) {} : _selectTab,
            ),
          ),
          const SizedBox(height: 32),
          AuthInset(
            child: AuthField(
              controller: _phoneController,
              label: 'Numero ya telefoni',
              hint: '07XXXXXXXX',
              keyboardType: TextInputType.phone,
            ),
          ),
          const SizedBox(height: 16),
          AuthInset(
            child: AuthField(
              controller: _passwordController,
              focusNode: _passwordFocus,
              label: "Ijambo ry'ibanga",
              hint: _signUp ? 'Byibura inyuguti 6' : null,
              password: true,
              onSubmitted: _signUp
                  ? null
                  : (_) => _isLoading ? null : _submit(),
            ),
          ),
          if (_signUp) ...[
            const SizedBox(height: 16),
            AuthInset(
              child: AuthField(
                controller: _confirmController,
                label: "Emeza ijambo ry'ibanga",
                password: true,
                onSubmitted: (_) => _isLoading ? null : _submit(),
              ),
            ),
          ],
          if (_errorMessage != null) AuthInset(child: AuthError(_errorMessage!)),
          const SizedBox(height: 32),
          AuthButton(
            label: _signUp ? 'Komeza' : 'Injira',
            loading: _isLoading,
            onPressed: _submit,
          ),
          if (!_signUp) _devLogins(),
        ],
      ),
    );
  }
}
