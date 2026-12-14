import 'package:flutter/material.dart';

import '../api_client.dart';
import '../widgets/brand.dart';
import '../auth_storage.dart';
import '../models/pregnancy.dart';
import '../utils/dates.dart';
import '../utils/save_pdf_io.dart'
    if (dart.library.js_interop) '../utils/save_pdf_web.dart';
import 'login_screen.dart';
import 'pregnancy_form_screen.dart';

/// Woman-facing home screen, where every login lands. [pregnancy] is null for
/// an account with no pregnancy record yet (just signed up, or registered by
/// a midwife); she can fill it in here, or pull down to refresh once the
/// midwife has. With a record she sees her status and downloads the Ifishi.
class DashboardScreen extends StatefulWidget {
  final Pregnancy? pregnancy;

  const DashboardScreen({super.key, this.pregnancy});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late Pregnancy? _pregnancy = widget.pregnancy;
  bool _isDownloading = false;

  Future<void> _logout() async {
    await AuthStorage.clearSession();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  /// Pull-to-refresh: picks up a record the midwife entered meanwhile.
  Future<void> _refresh() async {
    try {
      final pregnancy = await ApiClient.getActivePregnancy();
      if (mounted) setState(() => _pregnancy = pregnancy);
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _downloadCard() async {
    setState(() => _isDownloading = true);
    try {
      final bytes = await ApiClient.downloadCard();
      final open = await savePdf(
        bytes,
        'ifishi_${DateTime.now().millisecondsSinceEpoch}.pdf',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ifishi yawe yagurujwe neza ✓')),
        );
      }
      await open();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _isDownloading = false);
    }
  }

  List<Widget> _emptyAccount() {
    return [
      const SizedBox(height: 16),
      Card(
        elevation: 2,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const BrandMark(height: 88),
              const SizedBox(height: 16),
              const Text(
                "Nta makuru y'inda arabikwa",
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                "Uzuza amakuru y'inda yawe, cyangwa utegereze ko umuforomo "
                'ayakwandika ku ivuriro, hanyuma ukurure hasi kugira '
                'ngo uvugurure.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: Colors.grey),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const PregnancyFormScreen(),
                    ),
                  );
                },
                child: const Text("Uzuza amakuru y'inda"),
              ),
            ],
          ),
        ),
      ),
    ];
  }

  List<Widget> _pregnancyStatus(Pregnancy pregnancy) {
    // Live-calculated so the shown week is current even if the record is
    // a few weeks old.
    final weeks = weeksSince(pregnancy.lmpDate);
    return [
      Text(
        pregnancy.fullName,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 8),
      Text(
        'Utwite ibyumweru $weeks',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 18,
          color: Theme.of(context).colorScheme.primary,
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(height: 32),
      Card(
        elevation: 2,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Icon(
                Icons.description,
                size: 72,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 16),
              const Text(
                "Ifishi y'Ubuzima bw'Umubyeyi n'Umwana",
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                'Tapfa hano kuyikurura',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: Colors.grey),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: _isDownloading ? null : _downloadCard,
                child: _isDownloading
                    ? const SizedBox(
                        height: 24,
                        width: 24,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('📥 Pakurura Ifishi yanjye'),
              ),
            ],
          ),
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final pregnancy = _pregnancy;

    return Scaffold(
      appBar: AppBar(
        title: const BrandTitle('Murakaza neza'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Gusohoka',
            onPressed: _logout,
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            // Scrollable even when short, so pull-to-refresh always works.
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(24),
            children: [
              if (pregnancy == null)
                ..._emptyAccount()
              else
                ..._pregnancyStatus(pregnancy),
              const SizedBox(height: 24),
              Card(
                color: Colors.grey.shade200,
                elevation: 0,
                child: const Padding(
                  padding: EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Icon(Icons.school, color: Colors.grey, size: 32),
                      SizedBox(height: 8),
                      Text(
                        "Inyigisho z'ubuzima — Ejo hazaza",
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey, fontSize: 15),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
