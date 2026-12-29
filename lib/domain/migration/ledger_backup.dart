import '../capture/entities/capture_draft.dart';
import '../capture/entities/model_settings.dart';
import '../chat/entities/assistant_profile.dart';
import '../chat/entities/chat_faq.dart';
import '../chat/entities/chat_message.dart';
import '../ledger/entities/account.dart';
import '../ledger/entities/category.dart';
import '../ledger/entities/import_batch.dart';
import '../ledger/entities/ledger_transaction.dart';
import '../ledger/entities/recurring_rule.dart';

class BackupLimits {
  static const maxFileBytes = 20 * 1024 * 1024;
  static const format = 'bookkeeping.backup';
  static const version = 2;
  static const fileExtension = 'json';
}

class LedgerBackup {
  const LedgerBackup({
    required this.exportedAt,
    required this.platform,
    required this.appVersion,
    required this.budgetFen,
    required this.modelSettings,
    required this.accounts,
    required this.categories,
    required this.transactions,
    required this.drafts,
    required this.merchantMemory,
    this.includesAppData = false,
    this.assistantName = AssistantProfile.defaultName,
    this.chatFaqs = const [],
    this.disabledSkillIds = const {},
    this.chatHistory = const [],
    this.modelCatalog = const {},
    this.importBatches = const [],
    this.recurringRules = const [],
    this.categoryBudgets = const {},
  });

  final DateTime exportedAt;
  final String platform;
  final String appVersion;
  final int budgetFen;
  final ModelSettings modelSettings;
  final List<Account> accounts;
  final List<Category> categories;
  final List<LedgerTransaction> transactions;
  final List<CaptureDraft> drafts;
  final Map<String, String> merchantMemory;
  final bool includesAppData;
  final String assistantName;
  final List<ChatFaq> chatFaqs;
  final Set<String> disabledSkillIds;
  final List<ChatMessage> chatHistory;
  final Map<String, List<String>> modelCatalog;
  final List<ImportBatch> importBatches;
  final List<RecurringRule> recurringRules;
  final Map<String, int> categoryBudgets;
}

class BackupPreview {
  const BackupPreview({
    required this.fileName,
    required this.backup,
  });

  final String fileName;
  final LedgerBackup backup;

  int get transactionCount => backup.transactions.length;
  int get categoryCount => backup.categories.length;
  int get accountCount => backup.accounts.length;
  int get draftCount => backup.drafts.length;
}

class PickedBackupFile {
  const PickedBackupFile({
    required this.name,
    required this.bytes,
  });

  final String name;
  final List<int> bytes;
}

abstract class BackupFilePicker {
  Future<PickedBackupFile?> pick();
}
