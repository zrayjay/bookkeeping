import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/di/providers.dart';
import '../../application/ledger/ledger_commands.dart';
import '../../domain/ledger/entities/ledger_enums.dart';

class RecordPage extends ConsumerStatefulWidget {
  const RecordPage({super.key});

  @override
  ConsumerState<RecordPage> createState() => _RecordPageState();
}

class _RecordPageState extends ConsumerState<RecordPage> {
  final _amount = TextEditingController();
  final _merchant = TextEditingController();
  final _note = TextEditingController();
  TransactionType _type = TransactionType.expense;
  String? _accountId;
  String? _categoryId;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _amount.dispose();
    _merchant.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final result = await ref.read(addManualEntryProvider).call(
          AddManualEntryCommand(
            type: _type,
            amountYuan: _amount.text,
            accountId: _accountId ?? 'cash',
            categoryId: _categoryId ?? (_type == TransactionType.income ? 'income_other' : 'other'),
            merchant: _merchant.text,
            note: _note.text,
            occurredAt: DateTime.now(),
          ),
        );
    if (!mounted) return;
    result.fold(
      (_) {
        ref.read(ledgerTickProvider.notifier).bump();
        Navigator.of(context).pop();
      },
      (failure) => setState(() => _error = failure.message),
    );
    setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider).asData?.value ?? [];
    final categories = (ref.watch(categoriesProvider).asData?.value ?? [])
        .where((item) => _type == TransactionType.income ? item.type == TransactionType.income : item.type == TransactionType.expense)
        .toList();
    _accountId ??= accounts.isEmpty ? null : accounts.first.id;
    _categoryId ??= categories.isEmpty ? null : categories.first.id;

    return Scaffold(
      appBar: AppBar(title: const Text('记一笔')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          SegmentedButton<TransactionType>(
            segments: const [
              ButtonSegment(value: TransactionType.expense, label: Text('支出')),
              ButtonSegment(value: TransactionType.income, label: Text('收入')),
            ],
            selected: {_type},
            onSelectionChanged: (value) => setState(() {
              _type = value.first;
              _categoryId = null;
            }),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: '金额', prefixText: '¥ '),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _merchant,
            decoration: const InputDecoration(labelText: '商户或来源'),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _accountId,
            decoration: const InputDecoration(labelText: '账户'),
            items: accounts
                .map((item) => DropdownMenuItem<String>(value: item.id, child: Text(item.name)))
                .toList(),
            onChanged: (value) => setState(() => _accountId = value),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _categoryId,
            decoration: const InputDecoration(labelText: '分类'),
            items: categories
                .map((item) => DropdownMenuItem<String>(value: item.id, child: Text(item.name)))
                .toList(),
            onChanged: (value) => setState(() => _categoryId = value),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            decoration: const InputDecoration(labelText: '备注'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? '保存中...' : '保存'),
          ),
        ],
      ),
    );
  }
}
