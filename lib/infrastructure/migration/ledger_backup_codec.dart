import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../core/error/app_failure.dart';
import '../../core/money/money.dart';
import '../../core/result/result.dart';
import '../../core/time/local_time.dart';
import '../../domain/capture/entities/capture_draft.dart';
import '../../domain/capture/entities/model_settings.dart';
import '../../domain/ledger/entities/account.dart';
import '../../domain/ledger/entities/category.dart';
import '../../domain/ledger/entities/ledger_enums.dart';
import '../../domain/ledger/entities/ledger_transaction.dart';
import '../../domain/migration/ledger_backup.dart';

class LedgerBackupCodec {
  const LedgerBackupCodec();

  List<int> encode(LedgerBackup backup) {
    final payload = _payload(backup);
    final checksum = sha256.convert(utf8.encode(jsonEncode(payload))).toString();
    return utf8.encode(jsonEncode({...payload, 'checksum': checksum}));
  }

  Result<LedgerBackup> decode(List<int> bytes) {
    if (bytes.isEmpty) {
      return const Failure(AppFailure(FailureCode.migrationFailed, '备份文件是空的'));
    }
    if (bytes.length > BackupLimits.maxFileBytes) {
      return const Failure(AppFailure(FailureCode.migrationFailed, '备份文件超过 20 MB'));
    }
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map) {
        return const Failure(AppFailure(FailureCode.migrationFailed, '这不是有效的记账备份'));
      }
      final json = Map<String, Object?>.from(decoded);
      if (json['format'] != BackupLimits.format) {
        return const Failure(AppFailure(FailureCode.migrationFailed, '这不是记账 App 的备份文件'));
      }
      final version = json['version'];
      if (version is! int || version < 1) {
        return const Failure(AppFailure(FailureCode.migrationFailed, '备份版本无效'));
      }
      if (version > BackupLimits.version) {
        return const Failure(AppFailure(FailureCode.migrationFailed, '备份版本过高，请先升级 App'));
      }
      final checksum = json['checksum'];
      final payload = Map<String, Object?>.from(json)..remove('checksum');
      final backup = _fromPayload(payload);
      final expected = sha256.convert(utf8.encode(jsonEncode(_payload(backup)))).toString();
      if (checksum != expected) {
        return const Failure(AppFailure(FailureCode.migrationFailed, '备份文件已损坏，请重新导出'));
      }
      return Success(backup);
    } on AppFailure catch (failure) {
      return Failure(failure);
    } catch (_) {
      return const Failure(AppFailure(FailureCode.migrationFailed, '无法读取备份文件'));
    }
  }

  Map<String, Object?> _payload(LedgerBackup backup) {
    return {
      'format': BackupLimits.format,
      'version': BackupLimits.version,
      'exportedAt': backup.exportedAt.toIso8601String(),
      'platform': backup.platform,
      'appVersion': backup.appVersion,
      'budgetFen': backup.budgetFen,
      'modelSettings': {
        'enabled': backup.modelSettings.enabled,
        'baseUrl': backup.modelSettings.baseUrl,
        'model': backup.modelSettings.model,
        'vendorId': backup.modelSettings.vendorId,
      },
      'accounts': [
        for (final item in backup.accounts)
          {'id': item.id, 'name': item.name, 'sortOrder': item.sortOrder},
      ],
      'categories': [
        for (final item in backup.categories)
          {
            'id': item.id,
            'name': item.name,
            'type': item.type.name,
            'sortOrder': item.sortOrder,
          },
      ],
      'transactions': [
        for (final item in backup.transactions) _txToJson(item),
      ],
      'drafts': [
        for (final item in backup.drafts) _draftToJson(item),
      ],
      'merchantMemory': backup.merchantMemory,
    };
  }

  LedgerBackup _fromPayload(Map<String, Object?> json) {
    final accounts = _mapList(json['accounts']).map(_accountFromJson).toList();
    final categories = _mapList(json['categories']).map(_categoryFromJson).toList();
    final transactions = _mapList(json['transactions']).map(_txFromJson).toList();
    final drafts = _mapList(json['drafts']).map(_draftFromJson).toList();
    if (accounts.isEmpty || categories.isEmpty) {
      throw const AppFailure(FailureCode.migrationFailed, '备份里缺少账户或分类');
    }
    if (accounts.any((item) => item.id.trim().isEmpty || item.name.trim().isEmpty) ||
        categories.any((item) => item.id.trim().isEmpty || item.name.trim().isEmpty)) {
      throw const AppFailure(FailureCode.migrationFailed, '备份里有空的账户或分类');
    }
    final accountIds = accounts.map((item) => item.id).toSet();
    final categoryIds = categories.map((item) => item.id).toSet();
    if (accountIds.length != accounts.length || categoryIds.length != categories.length) {
      throw const AppFailure(FailureCode.migrationFailed, '备份里有重复的账户或分类');
    }
    for (final tx in transactions) {
      if (tx.id.trim().isEmpty || tx.amount.fen <= 0) {
        throw const AppFailure(FailureCode.migrationFailed, '备份里有无效账单');
      }
      if (!accountIds.contains(tx.accountId) || !categoryIds.contains(tx.categoryId)) {
        throw const AppFailure(FailureCode.migrationFailed, '备份里有账单引用了不存在的账户或分类');
      }
      if (tx.type == TransactionType.transfer &&
          (tx.counterAccountId == null ||
              tx.counterAccountId == tx.accountId ||
              !accountIds.contains(tx.counterAccountId))) {
        throw const AppFailure(FailureCode.migrationFailed, '备份里有无效转账');
      }
    }
    for (final draft in drafts) {
      if (draft.id.trim().isEmpty || draft.amount.fen <= 0) {
        throw const AppFailure(FailureCode.migrationFailed, '备份里有无效待确认账单');
      }
      if (!accountIds.contains(draft.accountId) || !categoryIds.contains(draft.categoryId)) {
        throw const AppFailure(FailureCode.migrationFailed, '备份里有待确认账单引用了不存在的账户或分类');
      }
    }
    final budgetFen = json['budgetFen'] is int ? json['budgetFen']! as int : 0;
    if (budgetFen < 0) {
      throw const AppFailure(FailureCode.migrationFailed, '备份里的预算无效');
    }
    final memoryRaw = json['merchantMemory'];
    final memory = <String, String>{};
    if (memoryRaw is Map) {
      memoryRaw.forEach((key, value) {
        final categoryId = '$value';
        if (categoryIds.contains(categoryId)) {
          memory['$key'] = categoryId;
        }
      });
    }
    final settingsRaw = json['modelSettings'];
    final settingsMap = settingsRaw is Map ? Map<String, Object?>.from(settingsRaw) : <String, Object?>{};
    return LedgerBackup(
      exportedAt: parseLocalTime('${json['exportedAt'] ?? ''}') ?? DateTime.fromMillisecondsSinceEpoch(0),
      platform: '${json['platform'] ?? ''}',
      appVersion: '${json['appVersion'] ?? ''}',
      budgetFen: budgetFen,
      modelSettings: ModelSettings(
        enabled: settingsMap['enabled'] == true,
        baseUrl: '${settingsMap['baseUrl'] ?? ''}',
        apiKey: '',
        model: '${settingsMap['model'] ?? ''}',
        vendorId: '${settingsMap['vendorId'] ?? ''}',
      ),
      accounts: accounts,
      categories: categories,
      transactions: transactions,
      drafts: drafts,
      merchantMemory: memory,
    );
  }

  List<Map<String, Object?>> _mapList(Object? raw) {
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map) Map<String, Object?>.from(item),
    ];
  }

  Account _accountFromJson(Map<String, Object?> json) {
    return Account(
      id: '${json['id'] ?? ''}',
      name: '${json['name'] ?? ''}',
      sortOrder: json['sortOrder'] is int ? json['sortOrder']! as int : 0,
    );
  }

  Category _categoryFromJson(Map<String, Object?> json) {
    return Category(
      id: '${json['id'] ?? ''}',
      name: '${json['name'] ?? ''}',
      type: TransactionType.values.byName('${json['type'] ?? 'expense'}'),
      sortOrder: json['sortOrder'] is int ? json['sortOrder']! as int : 0,
    );
  }

  Map<String, Object?> _txToJson(LedgerTransaction tx) {
    return {
      'id': tx.id,
      'type': tx.type.name,
      'amountFen': tx.amount.fen,
      'occurredAt': tx.occurredAt.toIso8601String(),
      'accountId': tx.accountId,
      'counterAccountId': tx.counterAccountId,
      'categoryId': tx.categoryId,
      'merchant': tx.merchant,
      'note': tx.note,
      'source': tx.source.name,
      'fingerprint': tx.fingerprint,
      'createdAt': tx.createdAt.toIso8601String(),
      'updatedAt': tx.updatedAt.toIso8601String(),
    };
  }

  LedgerTransaction _txFromJson(Map<String, Object?> json) {
    return LedgerTransaction(
      id: '${json['id'] ?? ''}',
      type: TransactionType.values.byName('${json['type'] ?? 'expense'}'),
      amount: Money.fromFen(_asInt(json['amountFen'])),
      occurredAt: parseLocalTime('${json['occurredAt']}') ?? DateTime.fromMillisecondsSinceEpoch(0),
      accountId: '${json['accountId'] ?? ''}',
      counterAccountId: json['counterAccountId'] == null ? null : '${json['counterAccountId']}',
      categoryId: '${json['categoryId'] ?? ''}',
      merchant: '${json['merchant'] ?? ''}',
      note: '${json['note'] ?? ''}',
      source: EntrySource.values.byName('${json['source'] ?? 'manual'}'),
      fingerprint: '${json['fingerprint'] ?? ''}',
      createdAt: parseLocalTime('${json['createdAt']}') ?? DateTime.fromMillisecondsSinceEpoch(0),
      updatedAt: parseLocalTime('${json['updatedAt']}') ?? DateTime.fromMillisecondsSinceEpoch(0),
    );
  }

  Map<String, Object?> _draftToJson(CaptureDraft draft) {
    return {
      'id': draft.id,
      'type': draft.type.name,
      'amountFen': draft.amount.fen,
      'occurredAt': draft.occurredAt.toIso8601String(),
      'accountId': draft.accountId,
      'counterAccountId': draft.counterAccountId,
      'categoryId': draft.categoryId,
      'merchant': draft.merchant,
      'note': draft.note,
      'source': draft.source.name,
      'fingerprint': draft.fingerprint,
      'rawText': draft.rawText,
      'reason': draft.reason,
      'status': draft.status.name,
      'createdAt': draft.createdAt.toIso8601String(),
    };
  }

  CaptureDraft _draftFromJson(Map<String, Object?> json) {
    return CaptureDraft(
      id: '${json['id'] ?? ''}',
      type: TransactionType.values.byName('${json['type'] ?? 'expense'}'),
      amount: Money.fromFen(_asInt(json['amountFen'])),
      occurredAt: parseLocalTime('${json['occurredAt']}') ?? DateTime.fromMillisecondsSinceEpoch(0),
      accountId: '${json['accountId'] ?? ''}',
      counterAccountId: json['counterAccountId'] == null ? null : '${json['counterAccountId']}',
      categoryId: '${json['categoryId'] ?? ''}',
      merchant: '${json['merchant'] ?? ''}',
      note: '${json['note'] ?? ''}',
      source: EntrySource.values.byName('${json['source'] ?? 'manual'}'),
      fingerprint: '${json['fingerprint'] ?? ''}',
      rawText: '${json['rawText'] ?? ''}',
      reason: '${json['reason'] ?? ''}',
      status: DraftStatus.values.byName('${json['status'] ?? 'pending'}'),
      createdAt: parseLocalTime('${json['createdAt']}') ?? DateTime.fromMillisecondsSinceEpoch(0),
    );
  }

  int _asInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.parse('$value');
  }
}
