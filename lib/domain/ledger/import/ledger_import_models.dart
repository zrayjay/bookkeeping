import '../../../core/money/money.dart';
import '../entities/ledger_enums.dart';

class ImportLimits {
  static const maxFileBytes = 5 * 1024 * 1024;
  static const maxRows = 5000;
}

enum ImportRowStatus { ready, skipped, error }

class ParsedImportEntry {
  const ParsedImportEntry({
    required this.type,
    required this.amount,
    required this.occurredAt,
    required this.accountId,
    required this.categoryId,
    required this.merchant,
    required this.note,
    required this.fingerprint,
    this.counterAccountId,
    this.categoryExplicit = false,
    this.createCategoryName,
  });

  final TransactionType type;
  final Money amount;
  final DateTime occurredAt;
  final String accountId;
  final String? counterAccountId;
  final String categoryId;
  final String merchant;
  final String note;
  final String fingerprint;
  final bool categoryExplicit;
  final String? createCategoryName;
}

class ImportPreviewRow {
  const ImportPreviewRow({
    required this.lineNumber,
    required this.status,
    required this.message,
    this.entry,
    this.merchant = '',
    this.amountText = '',
    this.typeLabel = '',
  });

  final int lineNumber;
  final ImportRowStatus status;
  final String message;
  final ParsedImportEntry? entry;
  final String merchant;
  final String amountText;
  final String typeLabel;
}

class ImportPreview {
  const ImportPreview({
    required this.fileName,
    required this.sourceLabel,
    required this.rows,
    this.notice,
  });

  final String fileName;
  final String sourceLabel;
  final List<ImportPreviewRow> rows;
  final String? notice;

  int get readyCount => rows.where((row) => row.status == ImportRowStatus.ready).length;
  int get skippedCount => rows.where((row) => row.status == ImportRowStatus.skipped).length;
  int get errorCount => rows.where((row) => row.status == ImportRowStatus.error).length;
}

class ImportCommitResult {
  const ImportCommitResult({
    required this.imported,
    required this.skipped,
    this.batchId,
  });

  final int imported;
  final int skipped;
  final String? batchId;
}

class SpreadsheetTable {
  const SpreadsheetTable(this.rows);

  final List<List<String>> rows;
}

class PickedImportFile {
  const PickedImportFile({
    required this.name,
    required this.bytes,
  });

  final String name;
  final List<int> bytes;
}
