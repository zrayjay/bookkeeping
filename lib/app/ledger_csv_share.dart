import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../application/ledger/export_ledger_csv.dart';
import 'share_sheet.dart';

Future<void> shareLedgerCsvFile({
  required BuildContext context,
  required ExportLedgerCsv exporter,
  required List<int> bytes,
  String? fileName,
}) async {
  final origin = shareSheetOrigin(context);
  final now = DateTime.now();
  final dir = await getTemporaryDirectory();
  final resolvedName = fileName ?? exporter.fileName(now);
  final file = File(p.join(dir.path, resolvedName));
  await file.writeAsBytes(bytes, flush: true);
  await Share.shareXFiles(
    [XFile(file.path, mimeType: 'text/csv', name: resolvedName)],
    subject: '记账流水',
    sharePositionOrigin: origin,
  );
}
