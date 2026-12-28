class ImportBatch {
  const ImportBatch({
    required this.id,
    required this.sourceLabel,
    required this.fileName,
    required this.importedCount,
    required this.skippedCount,
    required this.createdAt,
    this.undoneAt,
  });

  final String id;
  final String sourceLabel;
  final String fileName;
  final int importedCount;
  final int skippedCount;
  final DateTime createdAt;
  final DateTime? undoneAt;

  bool get undone => undoneAt != null;

  ImportBatch copyWith({DateTime? undoneAt}) {
    return ImportBatch(
      id: id,
      sourceLabel: sourceLabel,
      fileName: fileName,
      importedCount: importedCount,
      skippedCount: skippedCount,
      createdAt: createdAt,
      undoneAt: undoneAt ?? this.undoneAt,
    );
  }
}

enum ImportBatchStatus { undoable, undone, partiallyEdited }

class ImportBatchSnapshot {
  const ImportBatchSnapshot({
    required this.batch,
    required this.remainingCount,
    required this.modifiedCount,
  });

  final ImportBatch batch;
  final int remainingCount;
  final int modifiedCount;

  ImportBatchStatus get status {
    if (batch.undone || remainingCount == 0) return ImportBatchStatus.undone;
    if (modifiedCount > 0) return ImportBatchStatus.partiallyEdited;
    return ImportBatchStatus.undoable;
  }
}
