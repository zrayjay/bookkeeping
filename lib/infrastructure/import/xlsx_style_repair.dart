import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// WPS / 部分官方账单会把 Excel 内置格式号写进自定义 numFmt，excel 包会直接拒读。
List<int> repairXlsxStyles(List<int> bytes) {
  final archive = ZipDecoder().decodeBytes(bytes);
  var changed = false;
  final repaired = Archive();
  for (final file in archive.files) {
    if (file.name != 'xl/styles.xml') {
      repaired.addFile(file);
      continue;
    }
    final xml = utf8.decode(file.content as List<int>);
    final next = _remapBuiltinCustomFormats(xml);
    if (next == xml) {
      repaired.addFile(file);
      continue;
    }
    changed = true;
    final data = utf8.encode(next);
    repaired.addFile(ArchiveFile(file.name, data.length, data));
  }
  if (!changed) return bytes;
  return Uint8List.fromList(ZipEncoder().encode(repaired) ?? bytes);
}

String _remapBuiltinCustomFormats(String xml) {
  final ids = <int>{};
  for (final match in RegExp(r'<numFmt\b[^>]*numFmtId="(\d+)"').allMatches(xml)) {
    final id = int.parse(match.group(1)!);
    if (id < 164) ids.add(id);
  }
  if (ids.isEmpty) return xml;

  var nextId = 164;
  final mapping = <int, int>{};
  for (final id in ids.toList()..sort()) {
    mapping[id] = nextId;
    nextId += 1;
  }

  return xml.replaceAllMapped(RegExp(r'numFmtId="(\d+)"'), (match) {
    final id = int.parse(match.group(1)!);
    final mapped = mapping[id];
    if (mapped == null) return match.group(0)!;
    return 'numFmtId="$mapped"';
  });
}
