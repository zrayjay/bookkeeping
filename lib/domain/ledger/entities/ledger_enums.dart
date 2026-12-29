enum TransactionType { expense, income, transfer, refund }

enum EntrySource { manual, screenshot, camera, importFile, recurring }

enum DraftStatus { pending, confirmed, discarded }

enum CaptureSourceType { gallery, camera, share, accessibility }

extension EntrySourceLabel on EntrySource {
  String get label {
    switch (this) {
      case EntrySource.manual:
        return '手动';
      case EntrySource.screenshot:
        return '截图';
      case EntrySource.camera:
        return '拍照';
      case EntrySource.importFile:
        return '导入';
      case EntrySource.recurring:
        return '周期';
    }
  }
}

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
