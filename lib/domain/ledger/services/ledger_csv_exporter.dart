import '../../../core/time/local_time.dart';
import '../entities/account.dart';
import '../entities/category.dart';
import '../entities/ledger_enums.dart';
import '../entities/ledger_transaction.dart';

class LedgerCsvExporter {
  const LedgerCsvExporter();

  String export({
    required List<LedgerTransaction> transactions,
    required List<Account> accounts,
    required List<Category> categories,
  }) {
    final accountNames = {for (final item in accounts) item.id: item.name};
    final categoryNames = {for (final item in categories) item.id: item.name};
    final rows = <List<String>>[
      ['日期', '类型', '金额', '分类', '支付方式', '转入方式', '商户', '备注', '来源'],
    ];
    final sorted = List<LedgerTransaction>.of(transactions)
      ..sort((a, b) => a.occurredAt.compareTo(b.occurredAt));
    for (final tx in sorted) {
      rows.add([
        _date(tx.occurredAt),
        tx.type.label,
        tx.amount.formatYuan(withSymbol: false),
        categoryNames[tx.categoryId] ?? tx.categoryId,
        accountNames[tx.accountId] ?? tx.accountId,
        tx.counterAccountId == null ? '' : (accountNames[tx.counterAccountId!] ?? tx.counterAccountId!),
        tx.merchant,
        tx.note,
        tx.source.label,
      ]);
    }
    return rows.map(_encodeRow).join('\n');
  }

  String _date(DateTime value) {
    final local = asLocalTime(value);
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    return '${local.year}-$month-$day';
  }

  String _encodeRow(List<String> cells) {
    return cells.map(_escape).join(',');
  }

  String _escape(String value) {
    if (value.contains(',') || value.contains('"') || value.contains('\n') || value.contains('\r')) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }
}
