import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/di/providers.dart';
import '../../app/share_sheet.dart';
import '../../app/theme/account_icon_catalog.dart';
import '../../app/theme/app_theme.dart';
import '../../app/widgets/app_toast.dart';
import '../../core/logging/app_log.dart';
import '../../core/money/privacy_money.dart';
import '../../core/widgets/loading/app_loading.dart';
import '../../domain/ledger/import/ledger_import_models.dart';
import '../../domain/ledger/import/ledger_import_schema.dart';
import '../../infrastructure/import/import_template_writer.dart';
import '../../infrastructure/import/spreadsheet_reader.dart';
import '../ledger/actions/import_undo_action.dart';
import '../ledger/ledger_manage_page.dart';
import 'import_success_sheet.dart';

class ImportPage extends ConsumerStatefulWidget {
  const ImportPage({super.key});

  @override
  ConsumerState<ImportPage> createState() => _ImportPageState();
}

enum _ImportSource { wechat, alipay, template }

enum _PreviewFilter { all, ready, skipped, error }

class _ImportPageState extends ConsumerState<ImportPage>
    with WidgetsBindingObserver {
  ImportPreview? _preview;
  String? _error;
  bool _picking = false;
  bool _sharing = false;
  bool _importing = false;
  _ImportSource? _pickingSource;
  _PreviewFilter _filter = _PreviewFilter.all;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _clearSharing();
    }
  }

  void _clearSharing() {
    if (!_sharing || !mounted) return;
    setState(() => _sharing = false);
  }

  List<ImportPreviewRow> get _visibleRows {
    final preview = _preview;
    if (preview == null) return const [];
    return switch (_filter) {
      _PreviewFilter.all => preview.rows,
      _PreviewFilter.ready =>
        preview.rows
            .where((row) => row.status == ImportRowStatus.ready)
            .toList(),
      _PreviewFilter.skipped =>
        preview.rows
            .where((row) => row.status == ImportRowStatus.skipped)
            .toList(),
      _PreviewFilter.error =>
        preview.rows
            .where((row) => row.status == ImportRowStatus.error)
            .toList(),
    };
  }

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
            const Text(
              '选择导入来源',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            const Text(
              '微信、支付宝请直接选择官方导出的 Excel 或 CSV。自己整理的表格用模板导入。',
              style: TextStyle(
                fontSize: 12,
                color: AppTheme.secondary,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 12),
            _SourceCard(
              mark: accountIconGlyphForKey(
                'wechat',
                size: 24,
                color: const Color(0xFF07C160),
              ),
              tint: const Color(0xFF07C160),
              title: '导入微信账单',
              subtitle: '微信 → 我 → 服务 → 钱包 → 账单 → 常见问题 → 下载账单',
              loading: _picking && _pickingSource == _ImportSource.wechat,
              onTap: _picking ? null : () => _pickFile(_ImportSource.wechat),
            ),
            const SizedBox(height: 10),
            _SourceCard(
              mark: accountIconGlyphForKey(
                'alipay',
                size: 24,
                color: const Color(0xFF1677FF),
              ),
              tint: const Color(0xFF1677FF),
              title: '导入支付宝账单',
              subtitle: '支付宝 → 我的 → 账单 → 右上角更多 → 开具交易流水证明',
              loading: _picking && _pickingSource == _ImportSource.alipay,
              onTap: _picking ? null : () => _pickFile(_ImportSource.alipay),
            ),
            const SizedBox(height: 10),
            _SourceCard(
              icon: Icons.upload_file_rounded,
              tint: AppTheme.primary,
              title: '导入模板账单',
              subtitle: '使用记账模板，或自己整理的 Excel / CSV',
              loading: _picking && _pickingSource == _ImportSource.template,
              onTap: _picking ? null : () => _pickFile(_ImportSource.template),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: const TextStyle(color: AppTheme.expense, height: 1.4),
              ),
            ],
            if (_preview != null) ...[
              const SizedBox(height: 16),
              _PreviewSummary(
                preview: _preview!,
                filter: _filter,
                onFilter: (filter) => setState(() {
                  _filter = _filter == filter ? _PreviewFilter.all : filter;
                }),
              ),
              const SizedBox(height: 12),
              ..._visibleRows.map((row) => _PreviewTile(row: row)),
              const SizedBox(height: 16),
              AppButton(
                label: _preview!.readyCount == 0
                    ? '没有可导入的账单'
                    : '导入 ${_preview!.readyCount} 笔',
                filled: true,
                expand: true,
                loading: _importing,
                onPressed: _preview!.readyCount == 0 ? null : _commit,
              ),
            ],
            const SizedBox(height: 12),
            _GuideCard(
              onShare: _sharing ? null : _shareTemplate,
              sharing: _sharing,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _shareTemplate() async {
    if (_sharing) return;
    setState(() => _sharing = true);
    final origin = shareSheetOrigin(context);
    try {
      final bytes = const ImportTemplateWriter().buildXlsx();
      final dir = await getTemporaryDirectory();
      final file = File(p.join(dir.path, LedgerImportSchema.templateFileName));
      await file.writeAsBytes(bytes, flush: true);
      await Share.shareXFiles(
        [
          XFile(
            file.path,
            mimeType:
                'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            name: LedgerImportSchema.templateFileName,
          ),
        ],
        subject: '记账导入模板',
        sharePositionOrigin: origin,
      );
    } catch (error, stack) {
      await AppLog.error('import', '分享导入模板失败', error: error, stackTrace: stack);
      if (!mounted) return;
      showAppToast(context, '模板分享失败，请稍后重试', tone: AppToastTone.error);
    } finally {
      _clearSharing();
    }
  }

  Future<void> _pickFile(_ImportSource source) async {
    setState(() => _error = null);
    try {
      final picked = await ref.read(importFilePickerProvider).pick();
      if (picked == null) {
        return;
      }
      if (!mounted) return;
      setState(() {
        _picking = true;
        _pickingSource = source;
      });
      final table = const SpreadsheetReader().read(
        fileName: picked.name,
        bytes: picked.bytes,
      );
      if (table.isFailure) {
        setState(() {
          _preview = null;
          _error = table.failure.message;
        });
        return;
      }
      final preview = await ref
          .read(previewLedgerImportProvider)
          .call(fileName: picked.name, table: table.requireValue);
      if (!mounted) return;
      if (preview.isFailure) {
        setState(() {
          _preview = null;
          _error = preview.failure.message;
        });
        return;
      }
      final mismatch = _sourceMismatch(
        source,
        preview.requireValue.sourceLabel,
      );
      if (mismatch != null) {
        setState(() {
          _preview = null;
          _error = mismatch;
        });
        return;
      }
      setState(() {
        _preview = preview.requireValue;
        _filter = _PreviewFilter.all;
      });
    } catch (error, stack) {
      await AppLog.error('import', '读取导入文件失败', error: error, stackTrace: stack);
      if (!mounted) return;
      setState(() => _error = '读取文件失败，请换一个 Excel 或 CSV 再试');
    } finally {
      if (mounted) {
        setState(() {
          _picking = false;
          _pickingSource = null;
        });
      }
    }
  }

  String? _sourceMismatch(_ImportSource source, String sourceLabel) {
    return switch (source) {
      _ImportSource.wechat when sourceLabel != '微信支付账单' =>
        '这不是微信账单。请选择微信支付导出的 Excel 或 CSV。',
      _ImportSource.alipay when sourceLabel != '支付宝账单' =>
        '这不是支付宝账单。请选择支付宝导出的 Excel 或 CSV。',
      _ => null,
    };
  }

  Future<void> _commit() async {
    final preview = _preview;
    if (preview == null) return;
    setState(() => _importing = true);
    try {
      final result = await ref.read(commitLedgerImportProvider).call(preview);
      if (!mounted) return;
      if (result.isFailure) {
        showAppToast(context, result.failure.message, tone: AppToastTone.error);
        return;
      }
      ref.read(ledgerTickProvider.notifier).bump();
      if (mounted) setState(() => _importing = false);
      final value = result.requireValue;
      final navigator = Navigator.of(context);
      if (value.batchId == null) {
        showAppToast(
          context,
          '已导入 ${value.imported} 笔，跳过 ${value.skipped} 笔',
          tone: AppToastTone.success,
        );
        navigator.pop();
        return;
      }
      final action = await showImportSuccessSheet(
        context: context,
        imported: value.imported,
        skipped: value.skipped,
      );
      if (!mounted) return;
      if (action == ImportSuccessAction.undo) {
        final snapshot = await ref
            .read(getImportBatchSnapshotProvider)
            .call(value.batchId!);
        if (!mounted) return;
        if (snapshot == null) {
          showAppToast(context, '找不到这次导入', tone: AppToastTone.error);
        } else {
          await const ImportUndoCoordinator().undo(
            context: context,
            ref: ref,
            snapshot: snapshot,
          );
        }
      }
      if (!mounted) return;
      if (action == ImportSuccessAction.view) {
        await navigator.pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) =>
                LedgerManagePage(initialImportBatchId: value.batchId),
          ),
        );
      } else {
        navigator.pop();
      }
    } catch (error, stack) {
      await AppLog.error('import', '导入失败', error: error, stackTrace: stack);
      if (!mounted) return;
      showAppToast(context, '导入失败，请稍后重试', tone: AppToastTone.error);
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }
}

class _SourceCard extends StatelessWidget {
  const _SourceCard({
    this.icon,
    this.mark,
    required this.tint,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.loading = false,
  });

  final IconData? icon;
  final Widget? mark;
  final Color tint;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: tint.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: loading
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Center(child: mark ?? Icon(icon, color: tint)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppTheme.muted,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: AppTheme.muted),
            ],
          ),
        ),
      ),
    );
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
            const Text(
              'Excel 表格怎么填',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            const Text(
              '第一行保持表头。必填：日期、类型、金额。类型填支出、收入、转账或退款。金额用元，例如 28.00。',
              style: TextStyle(
                fontSize: 12,
                color: AppTheme.secondary,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final header in LedgerImportSchema.headers)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.chip,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      header,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              '分类、支付方式可留空。没有的分类会在导入时自动新增。旧表格里的账户列也可以导入。微信、支付宝导出的 Excel 或 CSV 可直接导入。交易关闭不计入收支，重复账单会自动跳过。',
              style: TextStyle(
                fontSize: 11,
                color: AppTheme.muted,
                height: 1.4,
              ),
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
  const _PreviewSummary({
    required this.preview,
    required this.filter,
    required this.onFilter,
  });

  final ImportPreview preview;
  final _PreviewFilter filter;
  final ValueChanged<_PreviewFilter> onFilter;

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
            Text(
              preview.fileName,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              '识别为${preview.sourceLabel}',
              style: const TextStyle(fontSize: 11, color: AppTheme.muted),
            ),
            if (preview.notice != null) ...[
              const SizedBox(height: 8),
              Text(
                preview.notice!,
                style: const TextStyle(
                  fontSize: 11,
                  color: AppTheme.copper,
                  height: 1.4,
                ),
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                _Stat(
                  label: '可导入',
                  value: '${preview.readyCount}',
                  color: AppTheme.income,
                  selected: filter == _PreviewFilter.ready,
                  onTap: () => onFilter(_PreviewFilter.ready),
                ),
                _Stat(
                  label: '跳过',
                  value: '${preview.skippedCount}',
                  color: AppTheme.copper,
                  selected: filter == _PreviewFilter.skipped,
                  onTap: () => onFilter(_PreviewFilter.skipped),
                ),
                _Stat(
                  label: '错误',
                  value: '${preview.errorCount}',
                  color: AppTheme.expense,
                  selected: filter == _PreviewFilter.error,
                  onTap: () => onFilter(_PreviewFilter.error),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.label,
    required this.value,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String value;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            color: selected
                ? color.withValues(alpha: 0.12)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            children: [
              Text(
                value,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: const TextStyle(fontSize: 11, color: AppTheme.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PreviewTile extends ConsumerWidget {
  const _PreviewTile({required this.row});

  final ImportPreviewRow row;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hideAmounts = ref.watch(privacyHiddenProvider);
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
                  Text(
                    '第 ${row.lineNumber} 行',
                    style: const TextStyle(fontSize: 11, color: AppTheme.muted),
                  ),
                  const Spacer(),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                [
                  if (row.typeLabel.isNotEmpty) row.typeLabel,
                  if (row.merchant.isNotEmpty) row.merchant,
                  if (row.amountText.isNotEmpty)
                    privacyText(row.amountText, hidden: hideAmounts),
                ].join(' · '),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(
                privacyText(row.message, hidden: hideAmounts),
                style: const TextStyle(fontSize: 11, color: AppTheme.secondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
