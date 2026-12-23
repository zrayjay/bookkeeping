import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/money/money.dart';
import '../../../core/result/result.dart';
import '../../../core/time/local_time.dart';
import '../entities/account.dart';
import '../entities/category.dart';
import '../entities/ledger_enums.dart';
import '../import/ledger_import_models.dart';
import '../import/ledger_import_schema.dart';

class LedgerImportParser {
  const LedgerImportParser();

  Result<ImportPreview> parse({
    required String fileName,
    required SpreadsheetTable table,
    required List<Account> accounts,
    required List<Category> categories,
    required DateTime now,
  }) {
    if (table.rows.length > ImportLimits.maxRows + 40) {
      return const Failure(AppFailure(FailureCode.importFailed, '表格行数过多，请拆成 5000 行以内再导入'));
    }

    final headerIndex = _findHeaderRow(table.rows);
    if (headerIndex == null) {
      return const Failure(
        AppFailure(FailureCode.importFailed, '没有找到表头。请使用模板，或确认表格包含日期、类型、金额'),
      );
    }

    final mapping = _mapHeaders(table.rows[headerIndex]);
    if (!mapping.containsKey('date') || !mapping.containsKey('amount')) {
      return const Failure(AppFailure(FailureCode.importFailed, '表头缺少日期或金额列'));
    }
    if (!mapping.containsKey('type') && !mapping.containsKey('direction') && !mapping.containsKey('tradeType')) {
      return const Failure(AppFailure(FailureCode.importFailed, '表头缺少类型或收/支列'));
    }

    final sourceLabel = _sourceLabel(mapping);
    final previewRows = <ImportPreviewRow>[];
    var dataCount = 0;

    for (var i = headerIndex + 1; i < table.rows.length; i++) {
      final raw = table.rows[i];
      if (_isEmptyRow(raw)) continue;
      dataCount += 1;
      if (dataCount > ImportLimits.maxRows) {
        return const Failure(AppFailure(FailureCode.importFailed, '表格行数过多，请拆成 5000 行以内再导入'));
      }
      previewRows.add(
        _parseRow(
          lineNumber: i + 1,
          raw: raw,
          mapping: mapping,
          accounts: accounts,
          categories: categories,
          now: now,
          sourceLabel: sourceLabel,
        ),
      );
    }

    if (previewRows.isEmpty) {
      return const Failure(AppFailure(FailureCode.importFailed, '表格里没有可导入的账单'));
    }

    return Success(
      ImportPreview(
        fileName: fileName,
        sourceLabel: sourceLabel,
        rows: previewRows,
      ),
    );
  }

  ImportPreviewRow _parseRow({
    required int lineNumber,
    required List<String> raw,
    required Map<String, int> mapping,
    required List<Account> accounts,
    required List<Category> categories,
    required DateTime now,
    required String sourceLabel,
  }) {
    String cell(String key) {
      final index = mapping[key];
      if (index == null || index >= raw.length) return '';
      return raw[index].trim();
    }

    final status = cell('status');
    if (_shouldSkipStatus(status)) {
      return ImportPreviewRow(
        lineNumber: lineNumber,
        status: ImportRowStatus.skipped,
        message: '交易状态为$status，已跳过',
        merchant: cell('merchant'),
        amountText: cell('amount'),
      );
    }

    var type = _parseType(cell('direction'), cell('type'), cell('tradeType'));
    if (type == null) {
      final rawType = [
        cell('direction'),
        cell('type'),
        cell('tradeType'),
      ].firstWhere((item) => item.isNotEmpty, orElse: () => '');
      if (_isNeutralType(rawType)) {
        return ImportPreviewRow(
          lineNumber: lineNumber,
          status: ImportRowStatus.skipped,
          message: '不计收支，已跳过',
          merchant: cell('merchant'),
          amountText: cell('amount'),
          typeLabel: rawType,
        );
      }
      return ImportPreviewRow(
        lineNumber: lineNumber,
        status: ImportRowStatus.error,
        message: '类型无法识别',
        merchant: cell('merchant'),
        amountText: cell('amount'),
        typeLabel: rawType,
      );
    }

    final occurredAt = parseImportDate(cell('date'));
    if (occurredAt == null) {
      return ImportPreviewRow(
        lineNumber: lineNumber,
        status: ImportRowStatus.error,
        message: '日期无法识别',
        merchant: cell('merchant'),
        amountText: cell('amount'),
        typeLabel: type.label,
      );
    }
    if (isAfterToday(occurredAt, now)) {
      return ImportPreviewRow(
        lineNumber: lineNumber,
        status: ImportRowStatus.error,
        message: '日期不能超过今天',
        merchant: cell('merchant'),
        amountText: cell('amount'),
        typeLabel: type.label,
      );
    }

    final amount = _parseAmount(cell('amount'));
    if (amount == null || amount.fen <= 0) {
      return ImportPreviewRow(
        lineNumber: lineNumber,
        status: ImportRowStatus.error,
        message: '金额必须大于 0',
        merchant: cell('merchant'),
        amountText: cell('amount'),
        typeLabel: type.label,
      );
    }

    final account = _resolveAccount(cell('account'), accounts, sourceLabel);
    if (account == null) {
      return ImportPreviewRow(
        lineNumber: lineNumber,
        status: ImportRowStatus.error,
        message: '账户无法识别',
        merchant: cell('merchant'),
        amountText: amount.formatYuan(),
        typeLabel: type.label,
      );
    }

    String? counterAccountId;
    if (type == TransactionType.transfer) {
      var counter = _resolveAccount(cell('counterAccount'), accounts, sourceLabel, allowDefault: false);
      counter ??= _resolveOfficialTransferCounter(
        tradeType: cell('tradeType'),
        merchant: cell('merchant'),
        note: cell('note'),
        account: account,
        accounts: accounts,
      );
      if (counter == null || counter.id == account.id) {
        return ImportPreviewRow(
          lineNumber: lineNumber,
          status: ImportRowStatus.error,
          message: '转账需要填写不同的转入账户',
          merchant: cell('merchant'),
          amountText: amount.formatYuan(),
          typeLabel: type.label,
        );
      }
      counterAccountId = counter.id;
    }

    final categoryResult = _resolveCategory(cell('category'), type, categories);
    if (categoryResult == null) {
      return ImportPreviewRow(
        lineNumber: lineNumber,
        status: ImportRowStatus.error,
        message: '没有可用分类',
        merchant: cell('merchant'),
        amountText: amount.formatYuan(),
        typeLabel: type.label,
      );
    }

    final merchant = cell('merchant').isEmpty ? '未填写商户' : cell('merchant');
    final noteParts = [
      if (cell('note').isNotEmpty) cell('note'),
      if (cell('tradeType').isNotEmpty && mapping.containsKey('type')) cell('tradeType'),
    ];
    final note = noteParts.join(' · ');
    final fingerprint = _fingerprint(
      occurredAt: occurredAt,
      type: type,
      amountFen: amount.fen,
      accountId: account.id,
      merchant: merchant,
      note: note,
      externalId: cell('externalId'),
    );
    return ImportPreviewRow(
      lineNumber: lineNumber,
      status: ImportRowStatus.ready,
      message: categoryResult.warning ?? '可导入',
      merchant: merchant,
      amountText: amount.formatYuan(),
      typeLabel: type.label,
      entry: ParsedImportEntry(
        type: type,
        amount: amount,
        occurredAt: occurredAt,
        accountId: account.id,
        counterAccountId: counterAccountId,
        categoryId: categoryResult.category.id,
        merchant: merchant,
        note: note,
        fingerprint: fingerprint,
        categoryExplicit: categoryResult.explicit,
      ),
    );
  }

  int? _findHeaderRow(List<List<String>> rows) {
    final limit = rows.length < 40 ? rows.length : 40;
    for (var i = 0; i < limit; i++) {
      final mapping = _mapHeaders(rows[i]);
      if (mapping.containsKey('date') && mapping.containsKey('amount')) {
        return i;
      }
    }
    return null;
  }

  Map<String, int> _mapHeaders(List<String> row) {
    final mapping = <String, int>{};
    for (var i = 0; i < row.length; i++) {
      final header = normalizeImportHeader(row[i]);
      if (header.isEmpty) continue;
      for (final entry in LedgerImportSchema.aliases.entries) {
        if (mapping.containsKey(entry.key)) continue;
        final matched = entry.value.any((alias) => normalizeImportHeader(alias) == header);
        if (matched) {
          mapping[entry.key] = i;
        }
      }
    }
    return mapping;
  }

  String _sourceLabel(Map<String, int> mapping) {
    if (mapping.containsKey('externalId') && mapping.containsKey('status')) {
      if (mapping.containsKey('tradeType')) return '微信支付账单';
      return '支付宝账单';
    }
    if (mapping.containsKey('direction') && mapping.containsKey('externalId')) {
      return '支付宝账单';
    }
    return '记账模板';
  }

  bool _isEmptyRow(List<String> row) => row.every((cell) => cell.trim().isEmpty);

  bool _shouldSkipStatus(String status) {
    if (status.isEmpty) return false;
    return status.contains('关闭') ||
        status.contains('失败') ||
        status.contains('取消') ||
        status.contains('等待付款') ||
        status.contains('待付款') ||
        status.contains('未支付') ||
        status.contains('已全额退款') ||
        status.contains('已退款');
  }

  bool _isNeutralType(String raw) {
    final value = raw.trim();
    return value == '/' || value.contains('不计收支') || value.contains('中性');
  }

  TransactionType? _parseType(String direction, String type, String tradeType) {
    for (final candidate in [direction, type, tradeType]) {
      final parsed = _parseTypeValue(candidate);
      if (parsed != null) return parsed;
    }
    if (_isNeutralType(direction) || _isNeutralType(type) || _isNeutralType(tradeType)) {
      final hint = '$tradeType $type $direction';
      if (hint.contains('提现') ||
          hint.contains('充值') ||
          hint.contains('还款') ||
          hint.contains('转入') ||
          hint.contains('转出') ||
          hint.contains('转账')) {
        return TransactionType.transfer;
      }
    }
    return null;
  }

  TransactionType? _parseTypeValue(String rawValue) {
    final raw = rawValue.trim();
    if (raw.isEmpty) return null;
    switch (raw) {
      case '支出':
      case 'expense':
      case '支':
        return TransactionType.expense;
      case '收入':
      case 'income':
      case '收':
        return TransactionType.income;
      case '转账':
      case 'transfer':
        return TransactionType.transfer;
      case '退款':
      case 'refund':
        return TransactionType.refund;
    }
    if (raw.contains('退款')) return TransactionType.refund;
    if (raw.contains('收入')) return TransactionType.income;
    if (raw.contains('支出')) return TransactionType.expense;
    return null;
  }

  Money? _parseAmount(String raw) {
    final cleaned = raw.replaceAll('元', '').replaceAll('+', '').trim();
    final parsed = Money.parseYuan(cleaned);
    if (parsed is Failure<Money>) return null;
    return parsed.requireValue.abs();
  }

  Account? _resolveAccount(
    String raw,
    List<Account> accounts,
    String sourceLabel, {
    bool allowDefault = true,
  }) {
    final value = raw.trim();
    if (value.isNotEmpty) {
      for (final account in accounts) {
        if (account.name == value) return account;
      }
      final named = accounts.where((account) => value.contains(account.name) || account.name.contains(value)).toList()
        ..sort((a, b) => b.name.length.compareTo(a.name.length));
      if (named.isNotEmpty) return named.first;
      if (value.contains('微信') || value.contains('零钱')) {
        final wechat = _accountByIdOrName(accounts, 'wechat', '微信');
        if (wechat != null) return wechat;
      } else if (value.contains('支付宝') || value.contains('余额宝') || value.contains('花呗') || value == '余额' || value.contains('账户余额')) {
        final alipay = _accountByIdOrName(accounts, 'alipay', '支付宝');
        if (alipay != null) return alipay;
      }
      if (value.contains('银行') || value.contains('储蓄') || value.contains('信用卡')) {
        final bank = _accountByIdOrName(accounts, 'bank', '银行');
        if (bank != null) return bank;
      } else if (value.contains('现金')) {
        final cash = _accountByIdOrName(accounts, 'cash', '现金');
        if (cash != null) return cash;
      } else if (!_looksLikePaymentMethod(value)) {
        return null;
      }
    }
    if (!allowDefault) return null;
    if (sourceLabel == '微信支付账单') return _accountByIdOrName(accounts, 'wechat', '微信') ?? _firstAccount(accounts);
    if (sourceLabel == '支付宝账单') return _accountByIdOrName(accounts, 'alipay', '支付宝') ?? _firstAccount(accounts);
    return _accountById(accounts, 'cash') ?? _firstAccount(accounts);
  }

  Account? _accountById(List<Account> accounts, String id) {
    for (final account in accounts) {
      if (account.id == id) return account;
    }
    return null;
  }

  Account? _accountByIdOrName(List<Account> accounts, String id, String namePart) {
    final byId = _accountById(accounts, id);
    if (byId != null) return byId;
    for (final account in accounts) {
      if (account.name.contains(namePart)) return account;
    }
    return null;
  }

  Account? _firstAccount(List<Account> accounts) => accounts.isEmpty ? null : accounts.first;

  bool _looksLikePaymentMethod(String value) {
    return value.contains('微信') ||
        value.contains('零钱') ||
        value.contains('支付宝') ||
        value.contains('余额') ||
        value.contains('花呗') ||
        value.contains('银行') ||
        value.contains('储蓄') ||
        value.contains('信用卡') ||
        value.contains('现金') ||
        value.contains('云闪付');
  }

  Account? _resolveOfficialTransferCounter({
    required String tradeType,
    required String merchant,
    required String note,
    required Account account,
    required List<Account> accounts,
  }) {
    final hint = '$tradeType $merchant $note';
    Account? pick(String id, String name) {
      final found = _accountByIdOrName(accounts, id, name);
      if (found == null || found.id == account.id) return null;
      return found;
    }

    if (hint.contains('提现')) {
      return pick('cash', '现金') ?? pick('bank', '银行');
    }
    if (hint.contains('充值')) {
      return pick('bank', '银行') ?? pick('cash', '现金');
    }
    if (hint.contains('还款')) {
      return pick('bank', '银行') ?? pick('cash', '现金');
    }
    if (hint.contains('转入') || hint.contains('转出') || hint.contains('转账')) {
      return accounts.cast<Account?>().firstWhere((item) => item!.id != account.id, orElse: () => null);
    }
    return null;
  }

  _CategoryMatch? _resolveCategory(String raw, TransactionType type, List<Category> categories) {
    final expected = type == TransactionType.income ? TransactionType.income : TransactionType.expense;
    final pool = categories.where((item) => item.type == expected).toList();
    if (pool.isEmpty) return null;
    final name = raw.trim();
    if (name.isNotEmpty) {
      for (final category in pool) {
        if (category.name == name) {
          return _CategoryMatch(category);
        }
      }
    }
    final fallbackId = expected == TransactionType.income ? 'income_other' : 'other';
    final fallback = pool.cast<Category?>().firstWhere(
          (item) => item!.id == fallbackId,
          orElse: () => pool.first,
        )!;
    if (name.isEmpty) {
      return _CategoryMatch(fallback, explicit: false);
    }
    return _CategoryMatch(fallback, warning: '分类「$name」不存在，已记为${fallback.name}', explicit: false);
  }

  String _fingerprint({
    required DateTime occurredAt,
    required TransactionType type,
    required int amountFen,
    required String accountId,
    required String merchant,
    required String note,
    required String externalId,
  }) {
    if (externalId.isNotEmpty) {
      return 'import-$externalId';
    }
    final raw = [
      occurredAt.toIso8601String(),
      type.name,
      '$amountFen',
      accountId,
      merchant,
      note,
    ].join('|');
    return 'import-${sha256.convert(utf8.encode(raw))}';
  }
}

class _CategoryMatch {
  const _CategoryMatch(this.category, {this.warning, this.explicit = true});

  final Category category;
  final String? warning;
  final bool explicit;
}

DateTime? parseImportDate(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return null;

  final serial = double.tryParse(value);
  if (serial != null && serial >= 20000 && serial <= 80000) {
    final whole = serial.floor();
    final fraction = serial - whole;
    final date = DateTime(1899, 12, 30).add(Duration(days: whole));
    final millis = (fraction * 24 * 3600 * 1000).round();
    return date.add(Duration(milliseconds: millis));
  }

  final normalized = value
      .replaceAll('年', '-')
      .replaceAll('月', '-')
      .replaceAll('日', ' ')
      .replaceAll('/', '-')
      .replaceAll('.', '-')
      .trim();
  final iso = DateTime.tryParse(normalized.replaceFirst(' ', 'T'));
  if (iso != null) return asLocalTime(iso);

  final match = RegExp(
    r'^(\d{4})-(\d{1,2})-(\d{1,2})(?:\s+(\d{1,2}):(\d{1,2})(?::(\d{1,2}))?)?$',
  ).firstMatch(normalized);
  if (match == null) return null;
  return DateTime(
    int.parse(match[1]!),
    int.parse(match[2]!),
    int.parse(match[3]!),
    int.parse(match[4] ?? '0'),
    int.parse(match[5] ?? '0'),
    int.parse(match[6] ?? '0'),
  );
}
