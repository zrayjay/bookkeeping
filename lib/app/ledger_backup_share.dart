import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../application/migration/migration_commands.dart';
import 'share_sheet.dart';

Future<void> shareLedgerBackupFile({
  required BuildContext context,
  required ExportLedgerBackup exporter,
  required List<int> bytes,
}) async {
  final origin = shareSheetOrigin(context);
  final now = DateTime.now();
  final dir = await getTemporaryDirectory();
  final fileName = exporter.fileName(now);
  final file = File(p.join(dir.path, fileName));
  await file.writeAsBytes(bytes, flush: true);
  await Share.shareXFiles(
    [XFile(file.path, mimeType: 'application/json', name: fileName)],
    subject: '记账备份',
    sharePositionOrigin: origin,
  );
}
