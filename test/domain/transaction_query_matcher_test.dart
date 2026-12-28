import 'package:bookkeeping/core/money/money.dart';
import 'package:bookkeeping/domain/ledger/entities/category.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_transaction.dart';
import 'package:bookkeeping/domain/ledger/entities/transaction_query.dart';
import 'package:bookkeeping/domain/ledger/services/transaction_query_matcher.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const matcher = TransactionQueryMatcher();
  final now = DateTime(2026, 12, 28, 12);
  const categories = [
    Category(id: 'food', name: '餐饮', type: TransactionType.expense, sortOrder: 1),
    Category(id: 'salary', name: '工资', type: TransactionType.income, sortOrder: 2),
  ];

  LedgerTransaction tx({
    required String id,
    required String merchant,
    required String categoryId,
    required int fen,
    TransactionType type = TransactionType.expense,
    String note = '',
    String accountId = 'cash',
    String? counterAccountId,
    EntrySource source = EntrySource.manual,
    DateTime? occurredAt,
    String? importBatchId,
  }) {
    final time = occurredAt ?? DateTime(2026, 12, 20, 12);
    return LedgerTransaction(
      id: id,
      type: type,
      amount: Money.fromFen(fen),
      occurredAt: time,
      accountId: accountId,
      counterAccountId: counterAccountId,
      categoryId: categoryId,
      merchant: merchant,
      note: note,
      source: source,
      fingerprint: id,
      createdAt: time,
      updatedAt: time,
      importBatchId: importBatchId,
    );
  }

  test('keyword matches merchant, note, category and amount', () {
    final items = [
      tx(id: '1', merchant: '美团外卖', categoryId: 'food', fen: 1600, note: '午饭'),
      tx(id: '2', merchant: '地铁', categoryId: 'food', fen: 400, note: '通勤'),
      tx(id: '3', merchant: '公司', categoryId: 'salary', fen: 1600, type: TransactionType.income),
    ];

    expect(
      matcher.apply(
        transactions: items,
        categories: categories,
        query: const TransactionQuery(keyword: '美团', timeScope: TransactionTimeScope.all),
        now: now,
      ).items.map((item) => item.id),
      ['1'],
    );
    expect(
      matcher.apply(
        transactions: items,
        categories: categories,
        query: const TransactionQuery(keyword: '午饭', timeScope: TransactionTimeScope.all),
        now: now,
      ).items.map((item) => item.id),
      ['1'],
    );
    expect(
      matcher.apply(
        transactions: items,
        categories: categories,
        query: const TransactionQuery(keyword: '工资', timeScope: TransactionTimeScope.all),
        now: now,
      ).items.map((item) => item.id),
      ['3'],
    );
    expect(
      matcher
          .apply(
            transactions: items,
            categories: categories,
            query: const TransactionQuery(keyword: '16.00', timeScope: TransactionTimeScope.all),
            now: now,
          )
          .items
          .map((item) => item.id)
          .toSet(),
      {'1', '3'},
    );
  });

  test('filters are combined as intersection', () {
    final items = [
      tx(id: '1', merchant: '美团', categoryId: 'food', fen: 1600, source: EntrySource.importFile),
      tx(id: '2', merchant: '美团', categoryId: 'food', fen: 1600, source: EntrySource.manual),
      tx(
        id: '3',
        merchant: '美团',
        categoryId: 'food',
        fen: 1600,
        source: EntrySource.importFile,
        occurredAt: DateTime(2026, 11, 2, 12),
      ),
    ];

    final result = matcher.apply(
      transactions: items,
      categories: categories,
      query: TransactionQuery(
        keyword: '美团',
        timeScope: TransactionTimeScope.month,
        month: DateTime(2026, 12),
        source: EntrySource.importFile,
        categoryId: 'food',
      ),
      now: now,
    );

    expect(result.items.map((item) => item.id), ['1']);
    expect(result.count, 1);
    expect(result.expense.fen, 1600);
  });

  test('account filter matches transfer counter account', () {
    final items = [
      tx(
        id: '1',
        merchant: '转出',
        categoryId: 'food',
        fen: 1000,
        type: TransactionType.transfer,
        accountId: 'wechat',
        counterAccountId: 'alipay',
      ),
    ];

    final result = matcher.apply(
      transactions: items,
      categories: categories,
      query: const TransactionQuery(
        timeScope: TransactionTimeScope.all,
        accountId: 'alipay',
      ),
      now: now,
    );
    expect(result.items, hasLength(1));
  });

  test('import batch filter only keeps that batch', () {
    final items = [
      tx(id: '1', merchant: '面馆', categoryId: 'food', fen: 1600, importBatchId: 'batch-a'),
      tx(id: '2', merchant: '便利店', categoryId: 'food', fen: 300, importBatchId: 'batch-b'),
      tx(id: '3', merchant: '手工', categoryId: 'food', fen: 800),
    ];
    final result = matcher.apply(
      transactions: items,
      categories: categories,
      query: const TransactionQuery(
        timeScope: TransactionTimeScope.all,
        importBatchId: 'batch-a',
      ),
      now: now,
    );
    expect(result.items.map((item) => item.id), ['1']);
  });
}
