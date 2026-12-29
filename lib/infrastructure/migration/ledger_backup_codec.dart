import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../core/error/app_failure.dart';
import '../../core/money/money.dart';
import '../../core/result/result.dart';
import '../../core/time/local_time.dart';
import '../../domain/capture/entities/capture_draft.dart';
import '../../domain/capture/entities/model_settings.dart';
import '../../domain/chat/chat_history_codec.dart';
import '../../domain/chat/entities/assistant_profile.dart';
import '../../domain/chat/entities/chat_faq.dart';
import '../../domain/chat/entities/chat_message.dart';
import '../../domain/ledger/account_icon_keys.dart';
import '../../domain/ledger/category_icon_keys.dart';
import '../../domain/ledger/entities/account.dart';
import '../../domain/ledger/entities/category.dart';
import '../../domain/ledger/entities/import_batch.dart';
import '../../domain/ledger/entities/ledger_enums.dart';
import '../../domain/ledger/entities/ledger_transaction.dart';
import '../../domain/ledger/entities/recurring_rule.dart';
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
      final decoded = jsonDecode(utf8.decode(_stripBom(bytes)));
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
      final expected = sha256.convert(utf8.encode(jsonEncode(payload))).toString();
      if (checksum != expected) {
        return const Failure(AppFailure(FailureCode.migrationFailed, '备份文件已损坏，请重新导出'));
      }
      return Success(_fromPayload(payload));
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
      'exportedAt': storeLocalTime(backup.exportedAt),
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
          {
            'id': item.id,
            'name': item.name,
            'sortOrder': item.sortOrder,
            'iconKey': _normalizedAccountIconKey(item),
          },
      ],
      'categories': [
        for (final item in backup.categories)
          {
            'id': item.id,
            'name': item.name,
            'type': item.type.name,
            'sortOrder': item.sortOrder,
            'iconKey': _normalizedIconKey(item),
          },
      ],
      'transactions': [
        for (final item in backup.transactions) _txToJson(item),
      ],
      'drafts': [
        for (final item in backup.drafts) _draftToJson(item),
      ],
      'merchantMemory': backup.merchantMemory,
      'importBatches': [
        for (final batch in backup.importBatches) _batchToJson(batch),
      ],
      'recurringRules': [
        for (final rule in backup.recurringRules) _ruleToJson(rule),
      ],
      'categoryBudgets': backup.categoryBudgets,
      if (backup.includesAppData) ...{
        'assistantName': backup.assistantName,
        'chatFaqs': [
          for (final faq in backup.chatFaqs)
            {'id': faq.id, 'text': faq.text, 'sortOrder': faq.sortOrder},
        ],
        'disabledSkillIds': backup.disabledSkillIds.toList()..sort(),
        'chatHistory': ChatHistoryCodec.encode(backup.chatHistory),
        'modelCatalog': {
          for (final entry in backup.modelCatalog.entries) entry.key: entry.value,
        },
      },
    };
  }

  LedgerBackup _fromPayload(Map<String, Object?> json) {
    final accounts = _mapList(json['accounts'], '支付方式').map(_accountFromJson).toList();
    final categories = _mapList(json['categories'], '分类').map(_categoryFromJson).toList();
    final transactions = _mapList(json['transactions'], '账单').map(_txFromJson).toList();
    final drafts = _mapList(json['drafts'], '待确认账单').map(_draftFromJson).toList();
    final importBatches = json['importBatches'] == null
        ? const <ImportBatch>[]
        : _mapList(json['importBatches'], '导入记录').map(_batchFromJson).toList();
    final recurringRules = json['recurringRules'] == null
        ? const <RecurringRule>[]
        : _mapList(json['recurringRules'], '周期账').map(_ruleFromJson).toList();
    final categoryBudgetsRaw = json['categoryBudgets'];
    if (accounts.isEmpty || categories.isEmpty) {
      throw const AppFailure(FailureCode.migrationFailed, '备份里缺少支付方式或分类');
    }
    if (accounts.any((item) => item.id.trim().isEmpty || item.name.trim().isEmpty) ||
        categories.any((item) => item.id.trim().isEmpty || item.name.trim().isEmpty)) {
      throw const AppFailure(FailureCode.migrationFailed, '备份里有空的支付方式或分类');
    }
    if (categories.any((item) => item.name.trim().length > 8)) {
      throw const AppFailure(FailureCode.migrationFailed, '备份里有超过 8 个字的分类');
    }
    if (!categories.any((item) => item.type == TransactionType.expense) ||
        !categories.any((item) => item.type == TransactionType.income)) {
      throw const AppFailure(FailureCode.migrationFailed, '备份里需要同时包含支出和收入分类');
    }
    final accountIds = accounts.map((item) => item.id).toSet();
    final categoryIds = categories.map((item) => item.id).toSet();
    if (accountIds.length != accounts.length || categoryIds.length != categories.length) {
      throw const AppFailure(FailureCode.migrationFailed, '备份里有重复的支付方式或分类');
    }
    final categoryNames = <String>{};
    for (final category in categories) {
      if (!categoryNames.add('${category.type.name}:${category.name.trim()}')) {
        throw const AppFailure(FailureCode.migrationFailed, '备份里有重复的分类名称');
      }
    }
    final categoryTypes = {for (final item in categories) item.id: item.type};
    final categoryBudgets = _categoryBudgets(
      categoryBudgetsRaw,
      categoryIds: categoryIds,
      categoryTypes: categoryTypes,
    );
    final recurringIds = <String>{};
    for (final rule in recurringRules) {
      if (rule.id.trim().isEmpty ||
          rule.amountFen <= 0 ||
          rule.interval < 1 ||
          rule.interval > 30 ||
          rule.type == TransactionType.refund) {
        throw const AppFailure(FailureCode.migrationFailed, '备份里有无效周期账');
      }
      if (!recurringIds.add(rule.id)) {
        throw const AppFailure(FailureCode.migrationFailed, '备份里有重复周期账');
      }
      final categoryType = categoryTypes[rule.categoryId];
      final expected = rule.type == TransactionType.income
          ? TransactionType.income
          : TransactionType.expense;
      if (categoryType != expected) {
        throw const AppFailure(FailureCode.migrationFailed, '备份里有周期账分类和收支类型不一致');
      }
      _validateRefs(
        accountIds: accountIds,
        categoryIds: categoryIds,
        accountId: rule.accountId,
        counterAccountId: rule.counterAccountId,
        categoryId: rule.categoryId,
        type: rule.type,
        missingMessage: '备份里有周期账引用了不存在的支付方式或分类',
        transferMessage: '备份里有无效转账周期账',
      );
    }
    final transactionIds = <String>{};
    for (final tx in transactions) {
      if (tx.id.trim().isEmpty || tx.amount.fen <= 0) {
        throw const AppFailure(FailureCode.migrationFailed, '备份里有无效账单');
      }
      if (!transactionIds.add(tx.id)) {
        throw const AppFailure(FailureCode.migrationFailed, '备份里有重复账单');
      }
      _validateRefs(
        accountIds: accountIds,
        categoryIds: categoryIds,
        accountId: tx.accountId,
        counterAccountId: tx.counterAccountId,
        categoryId: tx.categoryId,
        type: tx.type,
        missingMessage: '备份里有账单引用了不存在的支付方式或分类',
        transferMessage: '备份里有无效转账',
      );
    }
    final draftIds = <String>{};
    for (final draft in drafts) {
      if (draft.id.trim().isEmpty || draft.amount.fen <= 0) {
        throw const AppFailure(FailureCode.migrationFailed, '备份里有无效待确认账单');
      }
      if (!draftIds.add(draft.id)) {
        throw const AppFailure(FailureCode.migrationFailed, '备份里有重复待确认账单');
      }
      _validateRefs(
        accountIds: accountIds,
        categoryIds: categoryIds,
        accountId: draft.accountId,
        counterAccountId: draft.counterAccountId,
        categoryId: draft.categoryId,
        type: draft.type,
        missingMessage: '备份里有待确认账单引用了不存在的支付方式或分类',
        transferMessage: '备份里有无效转账待确认账单',
      );
    }
    if (json['budgetFen'] != null && json['budgetFen'] is! int) {
      throw const AppFailure(FailureCode.migrationFailed, '备份里的预算无效');
    }
    final budgetFen = json['budgetFen'] is int ? json['budgetFen']! as int : 0;
    if (budgetFen < 0) {
      throw const AppFailure(FailureCode.migrationFailed, '备份里的预算无效');
    }
    final memoryRaw = json['merchantMemory'];
    final memory = <String, String>{};
    if (memoryRaw is Map) {
      memoryRaw.forEach((key, value) {
        final merchant = '$key'.trim();
        final categoryId = '$value';
        if (merchant.isEmpty || !categoryIds.contains(categoryId)) {
          throw const AppFailure(FailureCode.migrationFailed, '备份里有无效的商户分类记忆');
        }
        memory[merchant] = categoryId;
      });
    } else if (memoryRaw != null) {
      throw const AppFailure(FailureCode.migrationFailed, '备份里有无效的商户分类记忆');
    }
    final settingsRaw = json['modelSettings'];
    final settingsMap = settingsRaw is Map ? Map<String, Object?>.from(settingsRaw) : <String, Object?>{};
    const appDataKeys = [
      'assistantName',
      'chatFaqs',
      'disabledSkillIds',
      'chatHistory',
      'modelCatalog',
    ];
    final presentAppDataKeys = appDataKeys.where(json.containsKey).length;
    if (presentAppDataKeys != 0 && presentAppDataKeys != appDataKeys.length) {
      throw const AppFailure(FailureCode.migrationFailed, '备份里的应用数据不完整');
    }
    final includesAppData = presentAppDataKeys == appDataKeys.length;
    return LedgerBackup(
      exportedAt: _requireTime(json['exportedAt'], '备份导出时间无效'),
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
      importBatches: importBatches,
      recurringRules: recurringRules,
      categoryBudgets: categoryBudgets,
      includesAppData: includesAppData,
      assistantName: includesAppData ? _assistantName(json['assistantName']) : AssistantProfile.defaultName,
      chatFaqs: includesAppData ? _chatFaqs(json['chatFaqs']) : const [],
      disabledSkillIds: includesAppData ? _skillIds(json['disabledSkillIds']) : const {},
      chatHistory: includesAppData ? _chatHistory(json['chatHistory']) : const [],
      modelCatalog: includesAppData ? _modelCatalog(json['modelCatalog']) : const {},
    );
  }

  String _assistantName(Object? raw) {
    final name = '${raw ?? ''}'.trim();
    if (name.isEmpty) return AssistantProfile.defaultName;
    if (name.length > AssistantProfile.maxLength) {
      throw const AppFailure(FailureCode.migrationFailed, '备份里的助手名字无效');
    }
    return name;
  }

  List<ChatFaq> _chatFaqs(Object? raw) {
    if (raw is! List) {
      throw const AppFailure(FailureCode.migrationFailed, '备份里的常见问题无效');
    }
    final faqs = <ChatFaq>[];
    final ids = <String>{};
    for (final item in raw) {
      if (item is! Map) {
        throw const AppFailure(FailureCode.migrationFailed, '备份里的常见问题无效');
      }
      final json = Map<String, Object?>.from(item);
      final id = '${json['id'] ?? ''}'.trim();
      final text = '${json['text'] ?? ''}'.trim();
      if (id.isEmpty || text.isEmpty || text.length > ChatFaq.maxLength) {
        throw const AppFailure(FailureCode.migrationFailed, '备份里有无效的常见问题');
      }
      if (!ids.add(id)) {
        throw const AppFailure(FailureCode.migrationFailed, '备份里有重复的常见问题');
      }
      faqs.add(
        ChatFaq(
          id: id,
          text: text,
          sortOrder: _asInt(json['sortOrder'], fallback: faqs.length + 1, message: '备份里有无效的常见问题'),
        ),
      );
    }
    faqs.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return faqs;
  }

  Set<String> _skillIds(Object? raw) {
    if (raw is! List) {
      throw const AppFailure(FailureCode.migrationFailed, '备份里的技能开关无效');
    }
    return {
      for (final item in raw)
        if ('$item'.trim().isNotEmpty) '$item'.trim(),
    };
  }

  List<ChatMessage> _chatHistory(Object? raw) {
    if (raw is! List) {
      throw const AppFailure(FailureCode.migrationFailed, '备份里的聊天记录无效');
    }
    for (final item in raw) {
      if (item is! Map) {
        throw const AppFailure(FailureCode.migrationFailed, '备份里的聊天记录无效');
      }
      final role = item['role']?.toString();
      if (role != 'user' && role != 'assistant') {
        throw const AppFailure(FailureCode.migrationFailed, '备份里的聊天记录无效');
      }
    }
    return ChatHistoryCodec.decode(raw);
  }

  Map<String, List<String>> _modelCatalog(Object? raw) {
    if (raw is! Map) {
      throw const AppFailure(FailureCode.migrationFailed, '备份里的模型列表无效');
    }
    final catalog = <String, List<String>>{};
    for (final entry in raw.entries) {
      if (entry.value is! List) {
        throw const AppFailure(FailureCode.migrationFailed, '备份里的模型列表无效');
      }
      catalog['${entry.key}'] = [
        for (final item in entry.value as List)
          if ('$item'.trim().isNotEmpty) '$item'.trim(),
      ];
    }
    return catalog;
  }

  void _validateRefs({
    required Set<String> accountIds,
    required Set<String> categoryIds,
    required String accountId,
    required String? counterAccountId,
    required String categoryId,
    required TransactionType type,
    required String missingMessage,
    required String transferMessage,
  }) {
    if (!accountIds.contains(accountId) || !categoryIds.contains(categoryId)) {
      throw AppFailure(FailureCode.migrationFailed, missingMessage);
    }
    if (counterAccountId != null &&
        (counterAccountId == accountId || !accountIds.contains(counterAccountId))) {
      throw AppFailure(FailureCode.migrationFailed, transferMessage);
    }
    if (type == TransactionType.transfer &&
        (counterAccountId == null || counterAccountId == accountId || !accountIds.contains(counterAccountId))) {
      throw AppFailure(FailureCode.migrationFailed, transferMessage);
    }
  }

  List<Map<String, Object?>> _mapList(Object? raw, String label) {
    if (raw == null) return const [];
    if (raw is! List) {
      throw AppFailure(FailureCode.migrationFailed, '备份里的$label列表无效');
    }
    return [
      for (final item in raw)
        if (item is Map)
          Map<String, Object?>.from(item)
        else
          throw AppFailure(FailureCode.migrationFailed, '备份里的$label列表无效'),
    ];
  }

  Account _accountFromJson(Map<String, Object?> json) {
    final account = Account(
      id: '${json['id'] ?? ''}',
      name: '${json['name'] ?? ''}',
      sortOrder: _asInt(json['sortOrder'], fallback: 0, message: '备份里有无效支付方式'),
      iconKey: '${json['iconKey'] ?? ''}',
    );
    return Account(
      id: account.id,
      name: account.name,
      sortOrder: account.sortOrder,
      iconKey: _normalizedAccountIconKey(account),
    );
  }

  String _normalizedAccountIconKey(Account account) {
    return resolvedAccountIconKey(
      iconKey: account.iconKey,
      accountId: account.id,
      name: account.name,
    );
  }

  Category _categoryFromJson(Map<String, Object?> json) {
    final type = _enumByName(TransactionType.values, json['type'] ?? 'expense', '备份里有无效分类类型');
    if (type != TransactionType.expense && type != TransactionType.income) {
      throw const AppFailure(FailureCode.migrationFailed, '备份里有无效分类类型');
    }
    return Category(
      id: '${json['id'] ?? ''}',
      name: '${json['name'] ?? ''}',
      type: type,
      sortOrder: _asInt(json['sortOrder'], fallback: 0, message: '备份里有无效分类'),
      iconKey: _normalizedIconKey(
        Category(
          id: '${json['id'] ?? ''}',
          name: '${json['name'] ?? ''}',
          type: type,
          sortOrder: 0,
          iconKey: '${json['iconKey'] ?? ''}',
        ),
      ),
    );
  }

  String _normalizedIconKey(Category category) {
    final key = category.iconKey.trim();
    if (isKnownCategoryIcon(key)) return key;
    return defaultIconKeyForCategory(
      category.id,
      income: category.type == TransactionType.income,
    );
  }

  Map<String, Object?> _txToJson(LedgerTransaction tx) {
    return {
      'id': tx.id,
      'type': tx.type.name,
      'amountFen': tx.amount.fen,
      'occurredAt': storeLocalTime(tx.occurredAt),
      'accountId': tx.accountId,
      'counterAccountId': tx.counterAccountId,
      'categoryId': tx.categoryId,
      'merchant': tx.merchant,
      'note': tx.note,
      'source': tx.source.name,
      'fingerprint': tx.fingerprint,
      'createdAt': storeLocalTime(tx.createdAt),
      'updatedAt': storeLocalTime(tx.updatedAt),
      if (tx.importBatchId != null) 'importBatchId': tx.importBatchId,
    };
  }

  LedgerTransaction _txFromJson(Map<String, Object?> json) {
    return LedgerTransaction(
      id: '${json['id'] ?? ''}',
      type: _enumByName(TransactionType.values, json['type'] ?? 'expense', '备份里有无效账单类型'),
      amount: Money.fromFen(_requirePositiveFen(json['amountFen'], '备份里有无效账单')),
      occurredAt: _requireTime(json['occurredAt'], '备份里有无效账单时间'),
      accountId: '${json['accountId'] ?? ''}',
      counterAccountId: json['counterAccountId'] == null ? null : '${json['counterAccountId']}',
      categoryId: '${json['categoryId'] ?? ''}',
      merchant: '${json['merchant'] ?? ''}',
      note: '${json['note'] ?? ''}',
      source: _enumByName(EntrySource.values, json['source'] ?? 'manual', '备份里有无效账单来源'),
      fingerprint: '${json['fingerprint'] ?? ''}',
      createdAt: _requireTime(json['createdAt'], '备份里有无效账单时间'),
      updatedAt: _requireTime(json['updatedAt'], '备份里有无效账单时间'),
      importBatchId: json['importBatchId'] == null ? null : '${json['importBatchId']}',
    );
  }

  Map<String, Object?> _batchToJson(ImportBatch batch) {
    return {
      'id': batch.id,
      'sourceLabel': batch.sourceLabel,
      'fileName': batch.fileName,
      'importedCount': batch.importedCount,
      'skippedCount': batch.skippedCount,
      'createdAt': storeLocalTime(batch.createdAt),
      if (batch.undoneAt != null) 'undoneAt': storeLocalTime(batch.undoneAt!),
    };
  }

  Map<String, Object?> _ruleToJson(RecurringRule rule) {
    return {
      'id': rule.id,
      'type': rule.type.name,
      'amountFen': rule.amountFen,
      'accountId': rule.accountId,
      'counterAccountId': rule.counterAccountId,
      'categoryId': rule.categoryId,
      'merchant': rule.merchant,
      'note': rule.note,
      'frequency': rule.frequency.name,
      'interval': rule.interval,
      'anchorDay': rule.anchorDay,
      'anchorMonth': rule.anchorMonth,
      'weekday': rule.weekday,
      'nextDueAt': storeLocalTime(rule.nextDueAt),
      'endAt': rule.endAt == null ? null : storeLocalTime(rule.endAt!),
      'enabled': rule.enabled,
      'autoPost': rule.autoPost,
      'lastPostedAt': rule.lastPostedAt == null ? null : storeLocalTime(rule.lastPostedAt!),
      'createdAt': storeLocalTime(rule.createdAt),
      'updatedAt': storeLocalTime(rule.updatedAt),
    };
  }

  RecurringRule _ruleFromJson(Map<String, Object?> json) {
    return RecurringRule(
      id: '${json['id'] ?? ''}',
      type: _enumByName(TransactionType.values, json['type'] ?? 'expense', '备份里有无效周期账类型'),
      amountFen: _requirePositiveFen(json['amountFen'], '备份里有无效周期账'),
      accountId: '${json['accountId'] ?? ''}',
      counterAccountId: json['counterAccountId'] == null ? null : '${json['counterAccountId']}',
      categoryId: '${json['categoryId'] ?? ''}',
      merchant: '${json['merchant'] ?? ''}',
      note: '${json['note'] ?? ''}',
      frequency: _enumByName(RecurringFrequency.values, json['frequency'] ?? 'monthly', '备份里有无效周期'),
      interval: _asInt(json['interval'], fallback: 1, message: '备份里有无效周期间隔'),
      anchorDay: _asInt(json['anchorDay'], fallback: 1, message: '备份里有无效周期日期'),
      anchorMonth: json['anchorMonth'] == null ? null : _asInt(json['anchorMonth'], message: '备份里有无效周期月份'),
      weekday: json['weekday'] == null ? null : _asInt(json['weekday'], message: '备份里有无效周期星期'),
      nextDueAt: _requireTime(json['nextDueAt'], '备份里有无效周期到期日'),
      endAt: json['endAt'] == null ? null : _requireTime(json['endAt'], '备份里有无效周期结束日'),
      enabled: json['enabled'] != false,
      autoPost: json['autoPost'] == true,
      lastPostedAt: json['lastPostedAt'] == null ? null : _requireTime(json['lastPostedAt'], '备份里有无效周期入账时间'),
      createdAt: _requireTime(json['createdAt'], '备份里有无效周期账时间'),
      updatedAt: _requireTime(json['updatedAt'], '备份里有无效周期账时间'),
    );
  }

  Map<String, int> _categoryBudgets(
    Object? raw, {
    required Set<String> categoryIds,
    required Map<String, TransactionType> categoryTypes,
  }) {
    if (raw == null) return {};
    if (raw is! Map) {
      throw const AppFailure(FailureCode.migrationFailed, '备份里有无效分类预算');
    }
    final budgets = <String, int>{};
    raw.forEach((key, value) {
      final id = '$key'.trim();
      final fen = value is int ? value : int.tryParse('$value');
      if (id.isEmpty ||
          fen == null ||
          fen < 0 ||
          !categoryIds.contains(id) ||
          categoryTypes[id] != TransactionType.expense) {
        throw const AppFailure(FailureCode.migrationFailed, '备份里有无效分类预算');
      }
      if (fen > 0) budgets[id] = fen;
    });
    return budgets;
  }

  ImportBatch _batchFromJson(Map<String, Object?> json) {
    return ImportBatch(
      id: '${json['id'] ?? ''}',
      sourceLabel: '${json['sourceLabel'] ?? ''}',
      fileName: '${json['fileName'] ?? ''}',
      importedCount: json['importedCount'] is int ? json['importedCount'] as int : 0,
      skippedCount: json['skippedCount'] is int ? json['skippedCount'] as int : 0,
      createdAt: _requireTime(json['createdAt'], '备份里有无效导入时间'),
      undoneAt: json['undoneAt'] == null ? null : _requireTime(json['undoneAt'], '备份里有无效撤销时间'),
    );
  }

  Map<String, Object?> _draftToJson(CaptureDraft draft) {
    return {
      'id': draft.id,
      'type': draft.type.name,
      'amountFen': draft.amount.fen,
      'occurredAt': storeLocalTime(draft.occurredAt),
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
      'createdAt': storeLocalTime(draft.createdAt),
    };
  }

  CaptureDraft _draftFromJson(Map<String, Object?> json) {
    return CaptureDraft(
      id: '${json['id'] ?? ''}',
      type: _enumByName(TransactionType.values, json['type'] ?? 'expense', '备份里有无效待确认账单类型'),
      amount: Money.fromFen(_requirePositiveFen(json['amountFen'], '备份里有无效待确认账单')),
      occurredAt: _requireTime(json['occurredAt'], '备份里有无效待确认账单时间'),
      accountId: '${json['accountId'] ?? ''}',
      counterAccountId: json['counterAccountId'] == null ? null : '${json['counterAccountId']}',
      categoryId: '${json['categoryId'] ?? ''}',
      merchant: '${json['merchant'] ?? ''}',
      note: '${json['note'] ?? ''}',
      source: _enumByName(EntrySource.values, json['source'] ?? 'manual', '备份里有无效待确认账单来源'),
      fingerprint: '${json['fingerprint'] ?? ''}',
      rawText: '${json['rawText'] ?? ''}',
      reason: '${json['reason'] ?? ''}',
      status: _enumByName(DraftStatus.values, json['status'] ?? 'pending', '备份里有无效待确认账单状态'),
      createdAt: _requireTime(json['createdAt'], '备份里有无效待确认账单时间'),
    );
  }

  DateTime _requireTime(Object? value, String message) {
    final parsed = parseLocalTime('${value ?? ''}');
    if (parsed == null) {
      throw AppFailure(FailureCode.migrationFailed, message);
    }
    return parsed;
  }

  int _requirePositiveFen(Object? value, String message) {
    final fen = _asInt(value, message: message);
    if (fen <= 0) {
      throw AppFailure(FailureCode.migrationFailed, message);
    }
    return fen;
  }

  int _asInt(Object? value, {int? fallback, required String message}) {
    if (value == null && fallback != null) return fallback;
    if (value is int) return value;
    throw AppFailure(FailureCode.migrationFailed, message);
  }

  T _enumByName<T extends Enum>(List<T> values, Object? raw, String message) {
    final name = '$raw';
    for (final value in values) {
      if (value.name == name) return value;
    }
    throw AppFailure(FailureCode.migrationFailed, message);
  }

  List<int> _stripBom(List<int> bytes) {
    if (bytes.length >= 3 && bytes[0] == 0xEF && bytes[1] == 0xBB && bytes[2] == 0xBF) {
      return bytes.sublist(3);
    }
    return bytes;
  }
}
