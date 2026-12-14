import 'package:flutter/material.dart';

import '../api_client.dart';
import '../auth_storage.dart';
import '../widgets/auth_shell.dart';
import 'pregnancy_gate.dart';

/// Sign-up step 2: the SMS code, then straight to the dashboard.
class OtpEntryScreen extends StatefulWidget {
  final String phoneNumber;

  /// Held only until the code is verified, then sent with it.
  final String password;

  const OtpEntryScreen({
    super.key,
    required this.phoneNumber,
    required this.password,
  });

  @override
  State<OtpEntryScreen> createState() => _OtpEntryScreenState();
}

class _OtpEntryScreenState extends State<OtpEntryScreen> {
  final _codeController = TextEditingController();
  bool _isVerifying = false;
  bool _isResending = false;
  String? _errorMessage;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    setState(() {
      _isVerifying = true;
      _errorMessage = null;
    });
    try {
      final result = await ApiClient.verifyOtp(
        widget.phoneNumber,
        _codeController.text.trim(),
        widget.password,
      );
      await AuthStorage.saveSession(
        result['token'] as String,
        result['phone_number'] as String,
      );
      if (!mounted) return;
      // Straight to the dashboard; nothing to go back to.
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const PregnancyGate()),
        (route) => false,
      );
    } on ApiException catch (e) {
      setState(() => _errorMessage = e.message);
    } finally {
      if (mounted) setState(() => _isVerifying = false);
    }
  }

  Future<void> _resend() async {
    setState(() {
      _isResending = true;
      _errorMessage = null;
    });
    try {
      await ApiClient.requestOtp(widget.phoneNumber);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Kode yongeye kwoherezwa')),
      );
    } on ApiException catch (e) {
      setState(() => _errorMessage = e.message);
    } finally {
      if (mounted) setState(() => _isResending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthShell(
      onBack: () => Navigator.of(context).pop(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Kode yoherejwe kuri',
            style: TextStyle(color: Colors.white70, fontSize: 18),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            widget.phoneNumber,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 28),
          AuthInset(
            child: AuthField(
              controller: _codeController,
              label: 'Kode',
              hint: '123456',
              keyboardType: TextInputType.number,
              maxLength: 6,
              centered: true,
              fontSize: 24,
              onSubmitted: (_) => _isVerifying ? null : _verify(),
            ),
          ),
          if (_errorMessage != null) AuthInset(child: AuthError(_errorMessage!)),
          const SizedBox(height: 32),
          AuthButton(label: 'Emeza', loading: _isVerifying, onPressed: _verify),
          const SizedBox(height: 12),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.white70),
            onPressed: _isResending ? null : _resend,
            child: _isResending
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white70,
                    ),
                  )
                : const Text('Ongera wandike kode'),
          ),
        ],
      ),
    );
  }
}
