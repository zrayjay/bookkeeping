import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/di/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../core/logging/app_log.dart';
import '../../core/widgets/loading/app_loading.dart';
import '../../domain/ledger/import/ledger_import_models.dart';
import '../../domain/ledger/import/ledger_import_schema.dart';
import '../../infrastructure/import/import_template_writer.dart';
import '../../infrastructure/import/spreadsheet_reader.dart';

class ImportPage extends ConsumerStatefulWidget {
  const ImportPage({super.key});

  @override
  ConsumerState<ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends ConsumerState<ImportPage> {
  ImportPreview? _preview;
  String? _error;
  bool _picking = false;
  bool _sharing = false;
  bool _importing = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.canvas,
      appBar: AppBar(title: const Text('导入账单')),
      body: LoadingOverlay(
        visible: _picking || _importing,
        message: _importing ? '正在导入账单' : '正在读取表格',
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            _GuideCard(onShare: _sharing ? null : _shareTemplate, sharing: _sharing),
            const SizedBox(height: 12),
            AppButton(
              label: '选择 Excel 或 CSV',
              icon: Icons.upload_file_rounded,
              filled: true,
              expand: true,
              loading: _picking,
              onPressed: _pickFile,
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: AppTheme.expense, height: 1.4)),
            ],
            if (_preview != null) ...[
              const SizedBox(height: 16),
              _PreviewSummary(preview: _preview!),
              const SizedBox(height: 12),
              ..._preview!.rows.take(80).map((row) => _PreviewTile(row: row)),
              if (_preview!.rows.length > 80)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    '仅展示前 80 行，导入时会处理全部 ${_preview!.rows.length} 行。',
                    style: const TextStyle(fontSize: 12, color: AppTheme.muted),
                  ),
                ),
              const SizedBox(height: 16),
              AppButton(
                label: _preview!.readyCount == 0 ? '没有可导入的账单' : '导入 ${_preview!.readyCount} 笔',
                filled: true,
                expand: true,
                loading: _importing,
                onPressed: _preview!.readyCount == 0 ? null : _commit,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _shareTemplate() async {
    setState(() => _sharing = true);
    try {
      final bytes = const ImportTemplateWriter().buildXlsx();
      final dir = await getTemporaryDirectory();
      final file = File(p.join(dir.path, LedgerImportSchema.templateFileName));
      await file.writeAsBytes(bytes, flush: true);
      await Share.shareXFiles(
        [
          XFile(
            file.path,
            mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            name: LedgerImportSchema.templateFileName,
          ),
        ],
        subject: '记账导入模板',
      );
    } catch (error, stack) {
      await AppLog.error('import', '分享导入模板失败', error: error, stackTrace: stack);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('模板分享失败，请稍后重试')));
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Future<void> _pickFile() async {
    setState(() {
      _picking = true;
      _error = null;
    });
    try {
      final picked = await ref.read(importFilePickerProvider).pick();
      if (picked == null) {
        return;
      }
      final table = const SpreadsheetReader().read(fileName: picked.name, bytes: picked.bytes);
      if (table.isFailure) {
        setState(() {
          _preview = null;
          _error = table.failure.message;
        });
        return;
      }
      final preview = await ref.read(previewLedgerImportProvider).call(
            fileName: picked.name,
            table: table.requireValue,
          );
      if (!mounted) return;
      if (preview.isFailure) {
        setState(() {
          _preview = null;
          _error = preview.failure.message;
        });
        return;
      }
      setState(() => _preview = preview.requireValue);
    } catch (error, stack) {
      await AppLog.error('import', '读取导入文件失败', error: error, stackTrace: stack);
      if (!mounted) return;
      setState(() => _error = '读取文件失败，请换一个 Excel 或 CSV 再试');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _commit() async {
    final preview = _preview;
    if (preview == null) return;
    setState(() => _importing = true);
    try {
      final result = await ref.read(commitLedgerImportProvider).call(preview);
      if (!mounted) return;
      if (result.isFailure) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result.failure.message)));
        return;
      }
      ref.read(ledgerTickProvider.notifier).bump();
      final value = result.requireValue;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已导入 ${value.imported} 笔，跳过 ${value.skipped} 笔')),
      );
      Navigator.of(context).pop();
    } catch (error, stack) {
      await AppLog.error('import', '导入失败', error: error, stackTrace: stack);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('导入失败，请稍后重试')));
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }
}

class _GuideCard extends StatelessWidget {
  const _GuideCard({required this.onShare, required this.sharing});

  final VoidCallback? onShare;
  final bool sharing;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.surface,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Excel 表格怎么填', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            const Text(
              '第一行保持表头。必填：日期、类型、金额。类型填支出、收入、转账或退款。金额用元，例如 28.00。',
              style: TextStyle(fontSize: 13, color: AppTheme.secondary, height: 1.45),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final header in LedgerImportSchema.headers)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppTheme.chip,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(header, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              '分类、账户可留空。也支持微信支付、支付宝导出的账单。重复账单会自动跳过。',
              style: TextStyle(fontSize: 12, color: AppTheme.muted, height: 1.4),
            ),
            const SizedBox(height: 12),
            AppButton(
              label: '分享导入模板',
              icon: Icons.ios_share_rounded,
              outlined: true,
              expand: true,
              loading: sharing,
              onPressed: onShare,
            ),
          ],
        ),
      ),
    );
  }
}

class _PreviewSummary extends StatelessWidget {
  const _PreviewSummary({required this.preview});

  final ImportPreview preview;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.surface,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(preview.fileName, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text('识别为${preview.sourceLabel}', style: const TextStyle(fontSize: 12, color: AppTheme.muted)),
            const SizedBox(height: 10),
            Row(
              children: [
                _Stat(label: '可导入', value: '${preview.readyCount}', color: AppTheme.income),
                _Stat(label: '跳过', value: '${preview.skippedCount}', color: AppTheme.copper),
                _Stat(label: '错误', value: '${preview.errorCount}', color: AppTheme.expense),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.color});

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: color)),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(fontSize: 12, color: AppTheme.muted)),
        ],
      ),
    );
  }
}

class _PreviewTile extends StatelessWidget {
  const _PreviewTile({required this.row});

  final ImportPreviewRow row;

  @override
  Widget build(BuildContext context) {
    final color = switch (row.status) {
      ImportRowStatus.ready => AppTheme.income,
      ImportRowStatus.skipped => AppTheme.copper,
      ImportRowStatus.error => AppTheme.expense,
    };
    final label = switch (row.status) {
      ImportRowStatus.ready => '可导入',
      ImportRowStatus.skipped => '跳过',
      ImportRowStatus.error => '错误',
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('第 ${row.lineNumber} 行', style: const TextStyle(fontSize: 12, color: AppTheme.muted)),
                  const Spacer(),
                  Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color)),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                [
                  if (row.typeLabel.isNotEmpty) row.typeLabel,
                  if (row.merchant.isNotEmpty) row.merchant,
                  if (row.amountText.isNotEmpty) row.amountText,
                ].join(' · '),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(row.message, style: const TextStyle(fontSize: 12, color: AppTheme.secondary)),
            ],
          ),
        ),
      ),
    );
  }
}
