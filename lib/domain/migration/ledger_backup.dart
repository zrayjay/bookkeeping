import '../capture/entities/capture_draft.dart';
import '../capture/entities/model_settings.dart';
import '../ledger/entities/account.dart';
import '../ledger/entities/category.dart';
import '../ledger/entities/ledger_transaction.dart';

class BackupLimits {
  static const maxFileBytes = 20 * 1024 * 1024;
  static const format = 'bookkeeping.backup';
  static const version = 1;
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
