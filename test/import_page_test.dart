import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bookkeeping/app/di/providers.dart';
import 'package:bookkeeping/app/theme/app_theme.dart';
import 'package:bookkeeping/core/widgets/loading/button_loading.dart';
import 'package:bookkeeping/domain/ledger/import/import_file_picker.dart';
import 'package:bookkeeping/domain/ledger/import/ledger_import_models.dart';
import 'package:bookkeeping/features/settings/import_page.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
// Transitive plugin interfaces used to hang the system share sheet in tests.
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
// ignore: depend_on_referenced_packages
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart';

class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.temporaryPath);

  final String temporaryPath;

  @override
  Future<String?> getTemporaryPath() async => temporaryPath;
}

class _HangingSharePlatform extends SharePlatform {
  _HangingSharePlatform(this.pending);

  final Completer<ShareResult> pending;
  var invoked = false;

  @override
  Future<ShareResult> shareXFiles(
    List<XFile> files, {
    String? subject,
    String? text,
    Rect? sharePositionOrigin,
    List<String>? fileNameOverrides,
  }) {
    invoked = true;
    return pending.future;
  }
}

class _FakePicker implements ImportFilePicker {
  _FakePicker({
    this.name = 'bill.csv',
    this.csv = '日期,类型,金额,分类,支付方式,商户\n2026-12-21,支出,16.00,餐饮,微信,面馆\n',
    this.cancel = false,
  });

  final String name;
  final String csv;
  final bool cancel;

  @override
  Future<PickedImportFile?> pick() async {
    if (cancel) return null;
    return PickedImportFile(
      name: name,
      bytes: utf8.encode(csv),
    );
  }
}

void main() {
  testWidgets('import page shows template columns and preview after picking a file', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          importFilePickerProvider.overrideWithValue(_FakePicker()),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const ImportPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('选择导入来源'), findsOneWidget);
    expect(find.text('导入微信账单'), findsOneWidget);
    expect(find.text('导入支付宝账单'), findsOneWidget);
    expect(find.byKey(const ValueKey('account-brand-wechat')), findsOneWidget);
    expect(find.byKey(const ValueKey('account-brand-alipay')), findsOneWidget);
    expect(find.text('导入模板账单'), findsOneWidget);
    expect(find.textContaining('官方导出的 Excel 或 CSV'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Excel 表格怎么填'), 240);
    expect(find.text('日期'), findsOneWidget);
    expect(find.text('转入方式'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('导入模板账单'), -240);
    await tester.tap(find.text('导入模板账单'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('bill.csv'), 240);
    expect(find.text('bill.csv'), findsOneWidget);
    expect(find.text('可导入'), findsWidgets);
    expect(find.textContaining('面馆'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('导入 1 笔'), 240);
    expect(find.text('导入 1 笔'), findsOneWidget);

    await tester.tap(find.text('导入 1 笔'));
    await tester.pumpAndSettle();
    expect(find.text('已导入 1 笔，跳过 0 笔'), findsOneWidget);
    expect(find.text('查看本次导入'), findsOneWidget);
    expect(find.text('撤销本次导入'), findsOneWidget);
    final viewButton = tester.getRect(find.widgetWithText(FilledButton, '查看本次导入'));
    final undoButton = tester.getRect(find.widgetWithText(OutlinedButton, '撤销本次导入'));
    expect(viewButton.width, closeTo(undoButton.width, 1));
    expect(viewButton.width, greaterThan(240));
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
    expect(await repo.listTransactions(), hasLength(1));
    expect((await repo.listTransactions()).single.importBatchId, isNotNull);
  });

  testWidgets('import success can open this batch and undo it', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          importFilePickerProvider.overrideWithValue(_FakePicker()),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const ImportPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('导入模板账单'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('导入 1 笔'), 240);
    await tester.tap(find.text('导入 1 笔'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('查看本次导入'));
    await tester.pumpAndSettle();
    expect(find.text('本次导入'), findsWidgets);
    expect(find.text('面馆'), findsOneWidget);
  });

  testWidgets('import success can undo this batch', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          importFilePickerProvider.overrideWithValue(_FakePicker()),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const ImportPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('导入模板账单'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('导入 1 笔'), 240);
    await tester.tap(find.text('导入 1 笔'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('撤销本次导入'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(await repo.listTransactions(), isEmpty);
  });

  testWidgets('wechat import rejects a template file', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          importFilePickerProvider.overrideWithValue(_FakePicker()),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const ImportPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('导入微信账单'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('这不是微信账单。请选择微信支付导出的 Excel 或 CSV。'), 240);
    expect(find.text('这不是微信账单。请选择微信支付导出的 Excel 或 CSV。'), findsOneWidget);
    expect(find.text('导入 1 笔'), findsNothing);
  });

  testWidgets('wechat and alipay import entries preview official headers', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          importFilePickerProvider.overrideWithValue(
            _FakePicker(
              name: '微信支付账单.csv',
              csv: '交易时间,交易类型,交易对方,商品,收/支,金额(元),支付方式,当前状态\n2026-12-21 12:30:00,商户消费,瑞幸咖啡,美式,支出,18.00,零钱,支付成功\n',
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const ImportPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('导入微信账单'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('识别为微信支付账单'), 240);
    expect(find.text('识别为微信支付账单'), findsOneWidget);
    expect(find.textContaining('瑞幸咖啡'), findsOneWidget);
    expect(find.text('可导入'), findsWidgets);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          importFilePickerProvider.overrideWithValue(
            _FakePicker(
              name: '支付宝交易明细.csv',
              csv: '交易时间,交易分类,交易对方,商品说明,收/支,金额,收/付款方式,交易状态\n2026-12-21 12:30:00,餐饮美食,瑞幸咖啡,美式,支出,18.00,余额,交易成功\n',
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const ImportPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('导入支付宝账单'), -240);
    await tester.tap(find.text('导入支付宝账单'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('识别为支付宝账单'), 240);
    expect(find.text('识别为支付宝账单'), findsOneWidget);
  });

  testWidgets('canceling the picker keeps the import page idle', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          importFilePickerProvider.overrideWithValue(_FakePicker(cancel: true)),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const ImportPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('导入微信账单'));
    await tester.pumpAndSettle();
    expect(find.text('导入微信账单'), findsOneWidget);
    expect(find.text('可导入'), findsNothing);
    expect(find.textContaining('这不是'), findsNothing);
  });

  testWidgets('alipay import rejects a wechat file and wechat preview shows incomplete notice', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          importFilePickerProvider.overrideWithValue(
            _FakePicker(
              name: '微信支付账单.csv',
              csv: '交易时间,交易类型,交易对方,商品,收/支,金额(元),支付方式,当前状态\n2026-12-21 12:30:00,商户消费,瑞幸咖啡,美式,支出,18.00,零钱,支付成功\n',
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const ImportPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('导入支付宝账单'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('这不是支付宝账单。请选择支付宝导出的 Excel 或 CSV。'), 240);
    expect(find.text('这不是支付宝账单。请选择支付宝导出的 Excel 或 CSV。'), findsOneWidget);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          importFilePickerProvider.overrideWithValue(
            _FakePicker(
              name: '微信支付账单流水文件.csv',
              csv: '微信支付账单明细\n共3笔记录\n交易时间,交易类型,交易对方,商品,收/支,金额(元),支付方式,当前状态\n2026-12-21 12:30:00,商户消费,瑞幸咖啡,美式,支出,18.00,零钱,支付成功\n',
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const ImportPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('导入微信账单'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.textContaining('文件写明 3 笔'), 240);
    expect(find.textContaining('文件写明 3 笔'), findsOneWidget);
    expect(find.text('识别为微信支付账单'), findsOneWidget);
  });

  testWidgets('alipay preview offers to create a missing category', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          importFilePickerProvider.overrideWithValue(
            _FakePicker(
              name: '支付宝交易明细.csv',
              csv: '交易时间,交易分类,交易对方,商品说明,收/支,金额,收/付款方式,交易状态\n2026-12-21 13:00:00,保险,平安保险,产险保费,支出,88.00,余额,交易成功\n',
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const ImportPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('导入支付宝账单'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('将新增分类「保险」'), 240);
    expect(find.text('将新增分类「保险」'), findsOneWidget);
    expect(find.textContaining('平安保险'), findsOneWidget);
  });

  testWidgets('wechat preview offers to create a missing category', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          importFilePickerProvider.overrideWithValue(
            _FakePicker(
              name: '微信支付账单.csv',
              csv: '交易时间,交易类型,交易对方,商品,收/支,金额(元),支付方式,当前状态\n2026-12-21 13:00:00,商户消费,街角小店,收款,支出,9.00,零钱,支付成功\n',
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const ImportPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('导入微信账单'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('将新增分类「商户消费」'), 240);
    expect(find.text('将新增分类「商户消费」'), findsOneWidget);
    expect(find.textContaining('街角小店'), findsOneWidget);
  });

  testWidgets('preview lists every skipped row and can filter by skip count', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final lines = <String>['交易时间,交易分类,交易对方,商品说明,收/支,金额,收/付款方式,交易状态'];
    for (var i = 0; i < 81; i++) {
      lines.add('2026-12-21 12:00:00,餐饮美食,商户$i,午饭,支出,1.00,余额,交易成功');
    }
    lines.add('2026-12-21 13:00:00,投资理财,余额宝,支付宝转入到余利宝,不计收支,55.00,账户余额,交易成功');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          importFilePickerProvider.overrideWithValue(
            _FakePicker(name: '支付宝交易明细.csv', csv: '${lines.join('\n')}\n'),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const ImportPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('导入支付宝账单'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('支付宝交易明细.csv'), 240);
    expect(find.textContaining('仅展示前 80 行'), findsNothing);
    await tester.tap(find.text('跳过'));
    await tester.pumpAndSettle();
    expect(find.textContaining('商户0'), findsNothing);
    expect(find.text('内部转入转出，已跳过'), findsOneWidget);
  });

  testWidgets('preview lists every error row and can filter by error count', (tester) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    final lines = <String>['日期,类型,金额,分类,支付方式,商户'];
    for (var i = 0; i < 81; i++) {
      lines.add('2026-12-21,支出,1.00,餐饮,微信,商户$i');
    }
    lines.add('2026-12-21,支出,0,餐饮,微信,金额错误');
    lines.add('不是日期,支出,2.00,餐饮,微信,日期错误');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          importFilePickerProvider.overrideWithValue(
            _FakePicker(name: 'errors.csv', csv: '${lines.join('\n')}\n'),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const ImportPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('导入模板账单'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('errors.csv'), 240);
    await tester.tap(find.text('错误'));
    await tester.pumpAndSettle();
    expect(find.textContaining('商户0'), findsNothing);
    expect(find.textContaining('金额错误'), findsOneWidget);
    expect(find.textContaining('日期错误'), findsOneWidget);
    expect(find.text('金额必须大于 0'), findsOneWidget);
    expect(find.text('日期无法识别'), findsOneWidget);
  });

  testWidgets('share template button stops loading after returning from another app', (
    tester,
  ) async {
    final tempDir = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('bk-import-share-'),
    ))!;
    final hangingShare = Completer<ShareResult>();
    final sharePlatform = _HangingSharePlatform(hangingShare);
    final previousSharePlatform = SharePlatform.instance;
    final previousPathProvider = PathProviderPlatform.instance;
    SharePlatform.instance = sharePlatform;
    PathProviderPlatform.instance = _FakePathProvider(tempDir.path);
    addTearDown(() async {
      SharePlatform.instance = previousSharePlatform;
      PathProviderPlatform.instance = previousPathProvider;
      if (!hangingShare.isCompleted) {
        hangingShare.complete(ShareResult.unavailable);
      }
      if (tempDir.existsSync()) {
        await tester.runAsync(() => tempDir.delete(recursive: true));
      }
    });

    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
          importFilePickerProvider.overrideWithValue(_FakePicker()),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const ImportPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('分享导入模板'), 240);
    await tester.tap(find.text('分享导入模板'));
    await tester.pump();
    for (var i = 0; i < 20 && !sharePlatform.invoked; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('模板分享失败，请稍后重试'), findsNothing);
    expect(sharePlatform.invoked, isTrue, reason: '应调起系统分享');
    expect(tester.widget<AppButton>(find.byType(AppButton)).loading, isTrue);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(tester.widget<AppButton>(find.byType(AppButton)).loading, isFalse);
    expect(find.text('分享导入模板'), findsOneWidget);

    hangingShare.complete(ShareResult.unavailable);
    await tester.pump();
  });
}
