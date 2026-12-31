import 'package:bookkeeping/app/di/providers.dart';
import 'package:bookkeeping/app/theme/app_overlay_colors.dart';
import 'package:bookkeeping/app/theme/app_theme.dart';
import 'package:bookkeeping/core/money/money.dart';
import 'package:bookkeeping/domain/capture/entities/capture_draft.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/features/inbox/inbox_page.dart';
import 'package:bookkeeping/infrastructure/testing/in_memory_ledger_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<InMemoryLedgerRepository> seededRepo() async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await repo.saveDraft(
      CaptureDraft(
        id: 'draft-1',
        type: TransactionType.expense,
        amount: const Money.fromFen(2550),
        occurredAt: DateTime(2026, 12, 25, 13),
        accountId: 'cash',
        categoryId: 'food',
        merchant: '模拟待确认',
        note: '',
        source: EntrySource.screenshot,
        fingerprint: 'draft-1',
        rawText: 'raw',
        reason: '模拟核对',
        status: DraftStatus.pending,
        createdAt: DateTime(2026, 12, 25, 13),
      ),
    );
    return repo;
  }

  Future<void> pumpInbox(
    WidgetTester tester,
    InMemoryLedgerRepository repo, {
    Size physicalSize = const Size(1080, 2400),
  }) async {
    tester.view.physicalSize = physicalSize;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const InboxPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Color buttonBackground(WidgetTester tester, String label) {
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, label),
    );
    return button.style!.backgroundColor!.resolve({})!;
  }

  double labelSize(WidgetTester tester, String label) {
    final text = tester.widget<Text>(find.text(label));
    if (text.style?.fontSize != null) {
      return text.style!.fontSize!;
    }
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, label),
    );
    return button.style!.textStyle!.resolve({})!.fontSize!;
  }

  testWidgets('draft actions stay on one line and use distinct colors', (
    tester,
  ) async {
    final repo = await seededRepo();
    await pumpInbox(tester, repo);

    expect(tester.takeException(), isNull);
    expect(find.text('丢弃'), findsOneWidget);
    expect(find.text('修改'), findsOneWidget);
    expect(find.text('确认入账'), findsOneWidget);

    expect(labelSize(tester, '丢弃'), lessThanOrEqualTo(14));
    expect(labelSize(tester, '修改'), lessThanOrEqualTo(14));
    expect(labelSize(tester, '确认入账'), lessThanOrEqualTo(14));

    final confirmText = tester.renderObject<RenderParagraph>(
      find.text('确认入账'),
    );
    expect(confirmText.size.height, lessThan(22));

    final discardColor = buttonBackground(tester, '丢弃');
    final editColor = buttonBackground(tester, '修改');
    final confirmColor = buttonBackground(tester, '确认入账');
    expect(discardColor, isNot(editColor));
    expect(discardColor, AppOverlayColors.light.dangerSoft);
    expect(editColor, AppTheme.primarySoft);
    expect(confirmColor, AppTheme.primary);

    final discard = tester.getRect(find.widgetWithText(FilledButton, '丢弃'));
    final edit = tester.getRect(find.widgetWithText(FilledButton, '修改'));
    final confirm = tester.getRect(find.widgetWithText(FilledButton, '确认入账'));
    expect(discard.height, greaterThanOrEqualTo(44));
    expect(edit.height, greaterThanOrEqualTo(44));
    expect(confirm.height, greaterThanOrEqualTo(44));
    expect(discard.right, lessThanOrEqualTo(edit.left));
    expect(edit.right, lessThanOrEqualTo(confirm.left));
    expect(confirm.right, lessThanOrEqualTo(360));
  });

  testWidgets('draft merchant, amount and nav title use compact type', (
    tester,
  ) async {
    final repo = await seededRepo();
    await pumpInbox(tester, repo);

    expect(tester.widget<Text>(find.text('模拟待确认')).style?.fontSize, 16);
    expect(tester.widget<Text>(find.text('¥25.50')).style?.fontSize, 20);

    final navTitle = tester.widget<AppBar>(find.byType(AppBar));
    final navStyle = navTitle.titleTextStyle ??
        Theme.of(tester.element(find.byType(AppBar))).appBarTheme.titleTextStyle;
    expect(navStyle?.fontSize, 17);
  });

  testWidgets('confirm label stays on one line on a narrow phone', (
    tester,
  ) async {
    final repo = await seededRepo();
    await pumpInbox(tester, repo, physicalSize: const Size(960, 1920));

    expect(tester.takeException(), isNull);
    final confirmText = tester.renderObject<RenderParagraph>(
      find.text('确认入账'),
    );
    expect(confirmText.size.height, lessThan(22));
    expect(
      tester.getRect(find.widgetWithText(FilledButton, '确认入账')).right,
      lessThanOrEqualTo(320),
    );
  });

  testWidgets('multiple drafts can be confirmed together', (tester) async {
    final repo = await seededRepo();
    await repo.saveDraft(
      CaptureDraft(
        id: 'draft-2',
        type: TransactionType.expense,
        amount: const Money.fromFen(1800),
        occurredAt: DateTime(2026, 12, 25, 14),
        accountId: 'cash',
        categoryId: 'food',
        merchant: '第二笔待确认',
        note: '',
        source: EntrySource.screenshot,
        fingerprint: 'draft-2',
        rawText: 'raw-2',
        reason: '模拟核对',
        status: DraftStatus.pending,
        createdAt: DateTime(2026, 12, 25, 14),
      ),
    );
    await pumpInbox(tester, repo);

    expect(find.text('全部确认'), findsOneWidget);
    expect(find.text('全部丢弃'), findsOneWidget);
    expect(find.text('确认入账'), findsNWidgets(2));

    await tester.tap(find.text('全部确认'));
    await tester.pumpAndSettle();

    expect(await repo.listPendingDrafts(), isEmpty);
    expect((await repo.listTransactions()).length, 2);
    expect(find.text('没有待确认记录'), findsOneWidget);
  });

  testWidgets('draft editor greys out the from account among transfer targets', (
    tester,
  ) async {
    final repo = InMemoryLedgerRepository();
    await repo.ensureSeeded();
    await repo.saveDraft(
      CaptureDraft(
        id: 'draft-transfer',
        type: TransactionType.transfer,
        amount: const Money.fromFen(500),
        occurredAt: DateTime(2026, 12, 25, 13),
        accountId: 'wechat',
        counterAccountId: 'cash',
        categoryId: 'food',
        merchant: '模拟转账',
        note: '',
        source: EntrySource.screenshot,
        fingerprint: 'draft-transfer',
        rawText: 'raw',
        reason: '模拟核对',
        status: DraftStatus.pending,
        createdAt: DateTime(2026, 12, 25, 13),
      ),
    );
    await pumpInbox(tester, repo);
    // 这个用例靠点 chip 改变选择，点空了必须当场失败，不能只警告。
    WidgetController.hitTestWarningShouldBeFatal = true;
    addTearDown(() => WidgetController.hitTestWarningShouldBeFatal = false);

    await tester.tap(find.text('修改'));
    // 弹层打开后一直有动画在跑，pumpAndSettle 等不到头，按固定时长等。
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.text('修改待确认'), findsOneWidget);

    // 「转入方式」那一排 chip：在它和「分类」之间的账户。
    List<ChoiceChip> targets() {
      final top = tester.getRect(find.text('转入方式')).bottom;
      return tester
          .widgetList<ChoiceChip>(find.byType(ChoiceChip))
          .where(
            (chip) =>
                tester.getRect(find.byWidget(chip)).top >= top &&
                tester.getRect(find.byWidget(chip)).top <
                    tester.getRect(find.text('分类')).top,
          )
          .toList();
    }

    List<String> labels() =>
        targets().map((chip) => (chip.label as Text).data!).toList();
    // 点不动的那些（当前的转出账户）。
    List<String> blocked() => targets()
        .where((chip) => chip.onSelected == null)
        .map((chip) => (chip.label as Text).data!)
        .toList();
    List<String> picked() => targets()
        .where((chip) => chip.selected)
        .map((chip) => (chip.label as Text).data!)
        .toList();

    // 从微信转出：微信留在转入里但点不动，选中的是现金。
    expect(labels(), ['微信', '支付宝', '现金', '银行卡']);
    expect(blocked(), ['微信']);
    expect(picked(), ['现金']);

    // 点置灰的微信没有反应。
    await tester.tap(find.widgetWithText(ChoiceChip, '微信').last);
    await tester.pump();
    expect(picked(), ['现金']);

    // 把转出改成现金：原来的转入正好是它自己，要清掉。
    await tester.tap(find.widgetWithText(ChoiceChip, '现金').first);
    await tester.pump();
    expect(labels(), ['微信', '支付宝', '现金', '银行卡']);
    expect(blocked(), ['现金']);
    expect(picked(), isEmpty);

    // 能直接存下来：转出现金、转入待选。不清掉原来的转入的话，
    // 保存会被「转入不能和转出相同」拦下，这次修改就白做了。
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text('修改待确认'), findsNothing);
    expect(find.textContaining('转账需要选择不同的转入方式'), findsNothing);

    final draft = (await repo.listPendingDrafts()).single;
    expect(draft.accountId, 'cash');
    expect(draft.counterAccountId, isNull);
  });
}
