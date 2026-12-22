import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:io';

import '../domain/capture/entities/capture_input.dart';
import '../domain/ledger/entities/ledger_enums.dart';
import '../features/home/home_page.dart';
import '../features/inbox/inbox_page.dart';
import '../features/record/record_page.dart';
import '../features/settings/settings_page.dart';
import '../features/transactions/transactions_page.dart';
import 'di/providers.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  int _index = 0;
  bool _capturing = false;

  Future<void> _recognizeScreenshot() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(source: ImageSource.gallery);
    if (file == null) {
      return;
    }
    setState(() => _capturing = true);
    final bytes = await File(file.path).readAsBytes();
    final fingerprint = sha256.convert(bytes).toString();
    final result = await ref.read(ingestCaptureProvider).call(
          CaptureInput(
            sourceType: CaptureSourceType.gallery,
            imagePath: file.path,
            capturedAt: DateTime.now(),
            fingerprint: fingerprint,
          ),
        );
    if (!mounted) return;
    setState(() => _capturing = false);
    ref.read(ledgerTickProvider.notifier).bump();
    final message = result.fold(
      (value) => value.transaction != null
          ? '已记 ${value.transaction!.amount.formatYuan()} · ${value.transaction!.merchant}'
          : '已放入待确认：${value.draft!.reason}',
      (failure) => failure.message,
    );
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    if (result.isSuccess && result.requireValue.draft != null) {
      setState(() => _index = 2);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = const [
      HomePage(),
      TransactionsPage(),
      InboxPage(),
      SettingsPage(),
    ];
    final titles = ['总账', '流水', '待确认', '设置'];

    return Scaffold(
      appBar: AppBar(title: Text(titles[_index])),
      body: pages[_index],
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          FloatingActionButton.extended(
            heroTag: 'capture',
            onPressed: _capturing ? null : _recognizeScreenshot,
            icon: _capturing
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.document_scanner_outlined),
            label: Text(_capturing ? '识别中' : '识别截图'),
          ),
          const SizedBox(height: 12),
          FloatingActionButton.extended(
            heroTag: 'record',
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const RecordPage()),
              );
            },
            icon: const Icon(Icons.edit_outlined),
            label: const Text('记一笔'),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (value) => setState(() => _index = value),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined), label: '总账'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), label: '流水'),
          NavigationDestination(icon: Icon(Icons.inbox_outlined), label: '待确认'),
          NavigationDestination(icon: Icon(Icons.settings_outlined), label: '设置'),
        ],
      ),
    );
  }
}
