enum TransactionType { expense, income, transfer, refund }

enum EntrySource { manual, screenshot, camera, importFile }

enum DraftStatus { pending, confirmed, discarded }

enum CaptureSourceType { gallery, camera, share, accessibility }

extension TransactionTypeLabel on TransactionType {
  String get label {
    switch (this) {
      case TransactionType.expense:
        return '支出';
      case TransactionType.income:
        return '收入';
      case TransactionType.transfer:
        return '转账';
      case TransactionType.refund:
        return '退款';
    }
  }
}
