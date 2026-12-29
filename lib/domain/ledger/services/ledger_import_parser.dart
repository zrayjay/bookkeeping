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

    final rows = _skipRefundsOfClosedTrades(
      previewRows,
      table: table,
      mapping: mapping,
    );

    return Success(
      ImportPreview(
        fileName: fileName,
        sourceLabel: sourceLabel,
        rows: rows,
        notice: _recordCountNotice(table.rows, rows.length),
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
    if (_isClosedStatus(status)) {
      return ImportPreviewRow(
        lineNumber: lineNumber,
        status: ImportRowStatus.skipped,
        message: '$status，不计收支，已跳过',
        merchant: cell('merchant'),
        amountText: cell('amount'),
      );
    }
    if (_shouldSkipStatus(status)) {
      return ImportPreviewRow(
        lineNumber: lineNumber,
        status: ImportRowStatus.skipped,
        message: '交易状态为$status，已跳过',
        merchant: cell('merchant'),
        amountText: cell('amount'),
      );
    }

    final moveHint =
        '${cell('tradeType')} ${cell('category')} ${cell('merchant')} ${cell('note')} ${cell('account')}';
    if (_isInternalWealthMove(moveHint)) {
      return ImportPreviewRow(
        lineNumber: lineNumber,
        status: ImportRowStatus.skipped,
        message: '内部转入转出，已跳过',
        merchant: cell('merchant'),
        amountText: cell('amount'),
        typeLabel: cell('direction').isNotEmpty ? cell('direction') : cell('tradeType'),
      );
    }
    if (_isCreditRepayment(moveHint) && !_looksLikeBank(_normalizePaymentMethod(cell('account')))) {
      return ImportPreviewRow(
        lineNumber: lineNumber,
        status: ImportRowStatus.skipped,
        message: '信用还款，已跳过',
        merchant: cell('merchant'),
        amountText: cell('amount'),
        typeLabel: cell('direction').isNotEmpty ? cell('direction') : cell('tradeType'),
      );
    }

    var type = _parseType(
      direction: cell('direction'),
      type: cell('type'),
      tradeType: cell('tradeType'),
      category: cell('category'),
      status: status,
      merchant: cell('merchant'),
      note: cell('note'),
      payment: cell('account'),
    );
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
          message: _neutralSkipMessage(
            '${cell('tradeType')} ${cell('category')} ${cell('merchant')} ${cell('note')}',
          ),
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

    var account = _resolveAccount(_normalizePaymentMethod(cell('account')), accounts, sourceLabel);
    String? counterAccountId;
    if (type == TransactionType.transfer) {
      final pair = _officialTransferPair(
        tradeType: cell('tradeType'),
        category: cell('category'),
        merchant: cell('merchant'),
        note: cell('note'),
        payment: _normalizePaymentMethod(cell('account')),
        sourceLabel: sourceLabel,
        accounts: accounts,
      );
      if (pair != null) {
        account = pair.$1;
        counterAccountId = pair.$2.id;
      } else {
        if (account == null) {
          return ImportPreviewRow(
            lineNumber: lineNumber,
            status: ImportRowStatus.error,
            message: '支付方式无法识别',
            merchant: cell('merchant'),
            amountText: amount.formatYuan(),
            typeLabel: type.label,
          );
        }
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
            message: '转账需要填写不同的转入方式',
            merchant: cell('merchant'),
            amountText: amount.formatYuan(),
            typeLabel: type.label,
          );
        }
        counterAccountId = counter.id;
      }
    }
    if (account == null) {
      return ImportPreviewRow(
        lineNumber: lineNumber,
        status: ImportRowStatus.error,
        message: '支付方式无法识别',
        merchant: cell('merchant'),
        amountText: amount.formatYuan(),
        typeLabel: type.label,
      );
    }

    final merchantRaw = _blankIfPlaceholder(cell('merchant'));
    final merchant = merchantRaw.isEmpty ? '未填写商户' : merchantRaw;
    final noteRaw = _blankIfPlaceholder(cell('note'));
    final rawCategory = _blankIfPlaceholder(cell('category'));
    var categoryResult = _resolveCategory(rawCategory, type, categories);
    if (rawCategory.isEmpty && _isOfficialSource(sourceLabel) && type != TransactionType.transfer) {
      categoryResult = _resolveOfficialMissingCategory(
            type: type,
            categories: categories,
            tradeType: _blankIfPlaceholder(cell('tradeType')),
            merchant: merchant,
            note: noteRaw,
          ) ??
          categoryResult;
    }
    if (type == TransactionType.transfer &&
        _isOfficialSource(sourceLabel) &&
        (categoryResult == null || categoryResult.error != null || categoryResult.createName != null)) {
      categoryResult = _resolveCategory('', type, categories);
    }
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
    if (categoryResult.error != null) {
      return ImportPreviewRow(
        lineNumber: lineNumber,
        status: ImportRowStatus.error,
        message: categoryResult.error!,
        merchant: cell('merchant'),
        amountText: amount.formatYuan(),
        typeLabel: type.label,
      );
    }

    final noteParts = [
      if (noteRaw.isNotEmpty) noteRaw,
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
      externalId: _blankIfPlaceholder(cell('externalId')),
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
        createCategoryName: categoryResult.createName,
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
    if (mapping.containsKey('tradeType')) return '微信支付账单';
    if (mapping.containsKey('direction') &&
        (mapping.containsKey('category') || mapping.containsKey('account') || mapping.containsKey('status'))) {
      return '支付宝账单';
    }
    if (mapping.containsKey('externalId') && mapping.containsKey('status')) {
      return '支付宝账单';
    }
    return '记账模板';
  }

  bool _isEmptyRow(List<String> row) => row.every((cell) => cell.trim().isEmpty);

  bool _shouldSkipStatus(String status) {
    if (status.isEmpty) return false;
    return status.contains('失败') ||
        status.contains('取消') ||
        status.contains('等待付款') ||
        status.contains('待付款') ||
        status.contains('未支付');
  }

  bool _isClosedStatus(String status) => status.contains('关闭');

  List<ImportPreviewRow> _skipRefundsOfClosedTrades(
    List<ImportPreviewRow> rows, {
    required SpreadsheetTable table,
    required Map<String, int> mapping,
  }) {
    String cell(List<String> raw, String key) {
      final index = mapping[key];
      if (index == null || index >= raw.length) return '';
      return raw[index].trim();
    }

    final anchors = <_ImportTradeAnchor>[];
    for (final row in rows) {
      if (row.lineNumber <= 0 || row.lineNumber > table.rows.length) continue;
      final raw = table.rows[row.lineNumber - 1];
      final occurredAt = parseImportDate(cell(raw, 'date'));
      final amount = _parseAmount(cell(raw, 'amount'));
      final merchant = _blankIfPlaceholder(cell(raw, 'merchant'));
      if (occurredAt == null || amount == null || merchant.isEmpty) continue;
      final closed = _isClosedStatus(cell(raw, 'status'));
      final expense = row.entry?.type == TransactionType.expense;
      if (!closed && !expense) continue;
      anchors.add(
        _ImportTradeAnchor(
          lineNumber: row.lineNumber,
          occurredAt: occurredAt,
          amountFen: amount.fen,
          merchant: merchant,
          closed: closed,
        ),
      );
    }

    final refunds = rows.where((row) {
      return row.status == ImportRowStatus.ready && row.entry?.type == TransactionType.refund;
    }).toList()
      ..sort((a, b) => a.entry!.occurredAt.compareTo(b.entry!.occurredAt));

    final skippedRefundLines = <int>{};
    final usedAnchorLines = <int>{};
    for (final refund in refunds) {
      final entry = refund.entry!;
      final merchant = _blankIfPlaceholder(entry.merchant);
      if (merchant.isEmpty || merchant == '未填写商户') continue;
      _ImportTradeAnchor? nearest;
      for (final anchor in anchors) {
        if (usedAnchorLines.contains(anchor.lineNumber)) continue;
        if (anchor.amountFen != entry.amount.fen || anchor.merchant != merchant) continue;
        if (anchor.occurredAt.isAfter(entry.occurredAt)) continue;
        if (nearest == null || anchor.occurredAt.isAfter(nearest.occurredAt)) {
          nearest = anchor;
        }
      }
      if (nearest == null || !nearest.closed) continue;
      usedAnchorLines.add(nearest.lineNumber);
      skippedRefundLines.add(refund.lineNumber);
    }

    if (skippedRefundLines.isEmpty) return rows;
    return [
      for (final row in rows)
        if (skippedRefundLines.contains(row.lineNumber))
          ImportPreviewRow(
            lineNumber: row.lineNumber,
            status: ImportRowStatus.skipped,
            message: '对应交易已关闭，不计收支，已跳过',
            merchant: row.merchant,
            amountText: row.amountText,
            typeLabel: row.typeLabel,
          )
        else
          row,
    ];
  }

  String _blankIfPlaceholder(String raw) {
    final value = raw.trim();
    if (value.isEmpty || value == '/') return '';
    return value;
  }

  bool _isNeutralType(String raw) {
    final value = raw.trim();
    return value == '/' || value.contains('不计收支') || value.contains('中性');
  }

  TransactionType? _parseType({
    required String direction,
    required String type,
    required String tradeType,
    required String category,
    required String status,
    required String merchant,
    required String note,
    required String payment,
  }) {
    final hint = '$direction $type $tradeType $category $status $merchant $note $payment';
    final refundHint = '$direction $type $tradeType $category $merchant $note';
    if (refundHint.contains('退款')) return TransactionType.refund;
    if (_isCreditRepayment('$tradeType $category $merchant $note $payment')) {
      return TransactionType.transfer;
    }
    if (_looksLikeWalletMove('$tradeType $type')) return TransactionType.transfer;
    if (_isNeutralType(direction) || _isNeutralType(type) || _isNeutralType(tradeType) || direction == '/') {
      if (hint.contains('收益')) return TransactionType.income;
      if (_looksLikeExternalTransfer(hint, payment)) return TransactionType.transfer;
      return null;
    }
    for (final candidate in [direction, type, tradeType]) {
      final parsed = _parseTypeValue(candidate);
      if (parsed != null) return parsed;
    }
    if (_looksLikeExternalTransfer(hint, payment)) return TransactionType.transfer;
    return null;
  }

  bool _isOfficialSource(String sourceLabel) {
    return sourceLabel == '微信支付账单' || sourceLabel == '支付宝账单';
  }

  bool _isCreditRepayment(String hint) {
    if (hint.contains('信用卡还款')) return false;
    return hint.contains('花呗还款') ||
        hint.contains('花呗主动还款') ||
        hint.contains('借呗还款') ||
        hint.contains('分付还款') ||
        (hint.contains('信用借还') && hint.contains('还款'));
  }

  bool _isInternalWealthMove(String hint) {
    if (hint.contains('收益')) return false;
    if (hint.contains('转出到银行') || hint.contains('转出到银行卡')) return false;
    if (_looksLikeBank(hint)) return false;
    return hint.contains('零钱通') ||
        hint.contains('理财通') ||
        hint.contains('余额宝') ||
        hint.contains('余利宝');
  }

  bool _looksLikeWalletMove(String hint) {
    return hint.contains('零钱充值') ||
        hint.contains('零钱提现') ||
        hint.contains('信用卡还款') ||
        hint.contains('提现') ||
        hint.contains('还款') ||
        (hint.contains('充值') && !hint.contains('充值缴费'));
  }

  bool _looksLikeExternalTransfer(String hint, String payment) {
    if (hint.contains('提现') ||
        hint.contains('充值') ||
        hint.contains('还款') ||
        hint.contains('转出到银行') ||
        hint.contains('转出到银行卡')) {
      return true;
    }
    return hint.contains('转入') && _looksLikeBank(payment);
  }

  bool _looksLikeBank(String value) {
    return value.contains('银行') || value.contains('储蓄') || value.contains('信用卡');
  }

  String _neutralSkipMessage(String hint) {
    if (hint.contains('买入') || hint.contains('卖出') || hint.contains('基金')) {
      return '理财买卖，已跳过';
    }
    if (hint.contains('余利宝') || hint.contains('余额宝') || hint.contains('零钱通') || hint.contains('理财通')) {
      return '内部转入转出，已跳过';
    }
    return '不计收支，已跳过';
  }

  String? _recordCountNotice(List<List<String>> rows, int actual) {
    final limit = rows.length < 40 ? rows.length : 40;
    final pattern = RegExp(r'共\s*(\d+)\s*笔');
    for (var i = 0; i < limit; i++) {
      final text = rows[i].join(' ');
      final match = pattern.firstMatch(text);
      if (match == null) continue;
      final declared = int.parse(match.group(1)!);
      if (declared > actual) {
        return '文件写明 $declared 笔，实际读到 $actual 笔有内容的记录。请重新导出后再导入。';
      }
      return null;
    }
    return null;
  }

  String _normalizePaymentMethod(String raw) {
    final value = raw.trim();
    if (value.isEmpty || value == '/') return '';
    return value;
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
      } else if (!_looksLikePaymentMethod(value) && !_isOfficialSource(sourceLabel)) {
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
        value.contains('云闪付') ||
        value.contains('亲属卡') ||
        value.contains('分付') ||
        value.contains('经营账户') ||
        value.contains('亲密付');
  }

  (Account, Account)? _officialTransferPair({
    required String tradeType,
    required String category,
    required String merchant,
    required String note,
    required String payment,
    required String sourceLabel,
    required List<Account> accounts,
  }) {
    final wallet = sourceLabel == '微信支付账单'
        ? _accountByIdOrName(accounts, 'wechat', '微信')
        : sourceLabel == '支付宝账单'
            ? _accountByIdOrName(accounts, 'alipay', '支付宝')
            : null;
    if (wallet == null) return null;
    final hint = '$tradeType $category $merchant $note $payment';
    final bank = _looksLikeBank(payment)
        ? (_resolveAccount(payment, accounts, sourceLabel, allowDefault: false) ??
            _accountByIdOrName(accounts, 'bank', '银行'))
        : _accountByIdOrName(accounts, 'bank', '银行');
    if (_isCreditRepayment(hint) && bank != null && bank.id != wallet.id) {
      return (bank, wallet);
    }
    if (hint.contains('提现') || hint.contains('还款') || hint.contains('转出到银行')) {
      if (bank == null || bank.id == wallet.id) return null;
      return (wallet, bank);
    }
    if (hint.contains('充值') || (hint.contains('转入') && _looksLikeBank(payment))) {
      final from = bank ?? _accountByIdOrName(accounts, 'cash', '现金');
      if (from == null || from.id == wallet.id) return null;
      return (from, wallet);
    }
    return null;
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
      return pick('bank', '银行') ?? pick('cash', '现金');
    }
    if (hint.contains('充值')) {
      return pick('bank', '银行') ?? pick('cash', '现金');
    }
    if (hint.contains('还款')) {
      return pick('bank', '银行') ?? pick('cash', '现金');
    }
    if (hint.contains('转入') ||
        hint.contains('转出') ||
        hint.contains('转账') ||
        hint.contains('余利宝') ||
        hint.contains('余额宝') ||
        hint.contains('零钱通') ||
        hint.contains('理财通')) {
      return accounts.cast<Account?>().firstWhere((item) => item!.id != account.id, orElse: () => null);
    }
    return null;
  }

  _CategoryMatch? _resolveOfficialMissingCategory({
    required TransactionType type,
    required List<Category> categories,
    required String tradeType,
    required String merchant,
    required String note,
  }) {
    final expected = type == TransactionType.income ? TransactionType.income : TransactionType.expense;
    final pool = categories.where((item) => item.type == expected).toList();
    if (pool.isEmpty) return null;

    if (type == TransactionType.refund || tradeType.contains('退款')) {
      return _resolveCategory('退款', type, categories);
    }

    final hint = '$tradeType $merchant';
    final contained = pool
        .where((item) => item.name != '其他' && item.name != '其他收入' && hint.contains(item.name))
        .toList()
      ..sort((a, b) => b.name.length.compareTo(a.name.length));
    if (contained.isNotEmpty) return _CategoryMatch(contained.first);

    if (type != TransactionType.income) {
      final keywordHint = '$tradeType $merchant $note';
      for (final entry in _importKeywordMap.entries) {
        if (!keywordHint.contains(entry.key)) continue;
        final matched = pool.where((item) => item.id == entry.value);
        if (matched.isNotEmpty) return _CategoryMatch(matched.first);
      }
    }

    final createName = _officialMissingCategoryName(
      type: type,
      tradeType: tradeType,
      merchant: merchant,
    );
    if (createName == null) return null;
    return _resolveCategory(createName, type, categories);
  }

  String? _officialMissingCategoryName({
    required TransactionType type,
    required String tradeType,
    required String merchant,
  }) {
    if (type == TransactionType.refund || tradeType.contains('退款')) return '退款';
    var name = tradeType.trim();
    if (name.endsWith('-退款')) {
      name = name.substring(0, name.length - 3).trim();
    }
    if (name.isNotEmpty && name != '/' && name != '其他' && name.length <= 8) {
      return name;
    }
    if (merchant.isNotEmpty && merchant != '未填写商户' && merchant.length <= 8) {
      return merchant;
    }
    return null;
  }

  static const _importKeywordMap = <String, String>{
    '瑞幸': 'food',
    '美团': 'food',
    '饿了么': 'food',
    '肯德基': 'food',
    '麦当劳': 'food',
    '星巴克': 'food',
    '食堂': 'food',
    '餐厅': 'food',
    '外卖': 'food',
    '烧腊': 'food',
    '饭店': 'food',
    '小吃': 'food',
    '美食': 'food',
    '滴滴': 'transport',
    '打车': 'transport',
    '地铁': 'transport',
    '公交': 'transport',
    '铁路': 'transport',
    '高铁': 'transport',
    '火车': 'transport',
    '客运': 'transport',
    '列车': 'transport',
    '加油': 'transport',
    '充电': 'transport',
    '话费': 'daily',
    '手机充值': 'daily',
    '盒马': 'daily',
    '超市': 'daily',
    '便利': 'daily',
    '京东': 'shopping',
    '淘宝': 'shopping',
    '拼多多': 'shopping',
    '医院': 'medical',
    '药店': 'medical',
    '电影': 'fun',
    '游戏': 'fun',
  };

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
      final seedId = _seedCategoryId(name, expected);
      if (seedId != null) {
        final seeded = pool.where((item) => item.id == seedId);
        if (seeded.isNotEmpty) return _CategoryMatch(seeded.first);
      }
      final mapped = _mapOfficialCategory(name, expected);
      if (mapped != null) {
        final matched = pool.where((item) => item.id == mapped || item.name == mapped);
        if (matched.isNotEmpty) return _CategoryMatch(matched.first);
      }
      final contained = pool.where((item) => name.contains(item.name)).toList()
        ..sort((a, b) => b.name.length.compareTo(a.name.length));
      if (contained.isNotEmpty) return _CategoryMatch(contained.first);
    }
    final fallbackId = expected == TransactionType.income ? 'income_other' : 'other';
    final fallback = pool.cast<Category?>().firstWhere(
          (item) => item!.id == fallbackId,
          orElse: () => pool.first,
        )!;
    if (name.isEmpty) {
      return _CategoryMatch(fallback, explicit: false);
    }
    if (name.length > 8) {
      return _CategoryMatch(fallback, error: '分类名称最多 8 个字');
    }
    return _CategoryMatch(
      fallback,
      warning: '将新增分类「$name」',
      explicit: true,
      createName: name,
    );
  }

  String? _seedCategoryId(String raw, TransactionType expected) {
    const expenseNames = <String, String>{
      '餐饮': 'food',
      '交通': 'transport',
      '日用': 'daily',
      '购物': 'shopping',
      '居住': 'housing',
      '医疗': 'medical',
      '娱乐': 'fun',
      '其他': 'other',
    };
    const incomeNames = <String, String>{
      '工资': 'salary',
      '其他收入': 'income_other',
    };
    final map = expected == TransactionType.income ? incomeNames : expenseNames;
    return map[raw];
  }

  String? _mapOfficialCategory(String raw, TransactionType expected) {
    const expenseMap = <String, String>{
      '餐饮美食': 'food',
      '交通出行': 'transport',
      '爱车养车': 'transport',
      '日用百货': 'daily',
      '生活服务': 'daily',
      '文化休闲': 'fun',
      '家居家装': 'housing',
      '充值缴费': 'daily',
    };
    const incomeMap = <String, String>{
      '收入': 'income_other',
    };
    final map = expected == TransactionType.income ? incomeMap : expenseMap;
    return map[raw];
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
  const _CategoryMatch(
    this.category, {
    this.warning,
    this.error,
    this.explicit = true,
    this.createName,
  });

  final Category category;
  final String? warning;
  final String? error;
  final bool explicit;
  final String? createName;
}

class _ImportTradeAnchor {
  const _ImportTradeAnchor({
    required this.lineNumber,
    required this.occurredAt,
    required this.amountFen,
    required this.merchant,
    required this.closed,
  });

  final int lineNumber;
  final DateTime occurredAt;
  final int amountFen;
  final String merchant;
  final bool closed;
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
