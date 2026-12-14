import 'package:flutter/material.dart';

import '../api_client.dart';
import '../auth_storage.dart';
import '../widgets/brand.dart';
import 'dashboard_screen.dart';
import 'login_screen.dart';

/// Entry point after authentication (both app start and fresh logins).
/// Checks the role first: this app is for mothers only, so a staff account is
/// signed out and sent back to the login screen with an explanation. Women
/// always land on the dashboard, which handles an account with no pregnancy
/// yet. An invalid token restarts the auth flow.
class PregnancyGate extends StatefulWidget {
  const PregnancyGate({super.key});

  @override
  State<PregnancyGate> createState() => _PregnancyGateState();
}

class _PregnancyGateState extends State<PregnancyGate> {
  late Future<Widget> _future;

  @override
  void initState() {
    super.initState();
    _future = _resolve();
  }

  Future<Widget> _resolve() async {
    try {
      final me = await ApiClient.getMe();
      if (me['role'] != 'woman') {
        await AuthStorage.clearSession();
        return const LoginScreen(notice: kMothersOnlyNotice);
      }
      final pregnancy = await ApiClient.getActivePregnancy();
      return DashboardScreen(pregnancy: pregnancy);
    } on ApiException catch (e) {
      if (e.statusCode == 401) {
        // Stale or revoked token: restart the auth flow.
        await AuthStorage.clearSession();
        return const LoginScreen();
      }
      rethrow;
    }
  }

  void _retry() {
    setState(() => _future = _resolve());
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Widget>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const BrandSplash();
        }
        if (snapshot.hasError) {
          return Scaffold(
            body: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      snapshot.error.toString(),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 16),
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton(
                      onPressed: _retry,
                      child: const Text('Ongera ugerageze'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        return snapshot.data!;
      },
    );
  }
}
