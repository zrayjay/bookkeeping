import 'dart:convert';
import 'dart:typed_data';

import 'gbk_table.dart';

/// Compact GBK codec for WeChat and Alipay CSV exports.
class GbkText {
  GbkText._();

  static final Uint16List _table = _loadTable();
  static final Map<int, int> _encode = _buildEncodeMap(_table);

  static List<int> encode(String input) {
    final out = <int>[];
    for (final codeUnit in input.codeUnits) {
      final packed = _encode[codeUnit];
      if (packed == null) {
        out.add(codeUnit);
        continue;
      }
      out.add((packed >> 8) & 0xFF);
      out.add(packed & 0xFF);
    }
    return out;
  }

  static String decode(List<int> input) {
    final codes = <int>[];
    var i = 0;
    while (i < input.length) {
      final lead = input[i];
      i += 1;
      if (lead < 0x80 || lead > 0xFF || i == input.length) {
        codes.add(lead);
        continue;
      }
      final trail = input[i] & 0xFF;
      i += 1;
      if (lead >= 0x81 && lead <= 0xFE && trail >= 0x40 && trail <= 0xFE && trail != 0x7F) {
        codes.add(_table[_index(lead, trail)]);
      } else {
        codes.add((lead << 8) + trail);
      }
    }
    return String.fromCharCodes(codes);
  }

  static Uint16List _loadTable() {
    final bytes = Uint8List.fromList(base64Decode(gbkTableBase64));
    final data = ByteData.sublistView(bytes);
    final table = Uint16List(bytes.length ~/ 2);
    for (var i = 0; i < table.length; i++) {
      table[i] = data.getUint16(i * 2, Endian.little);
    }
    return table;
  }

  static Map<int, int> _buildEncodeMap(Uint16List table) {
    final map = <int, int>{};
    for (var lead = 0x81; lead <= 0xFE; lead++) {
      for (var trail = 0x40; trail <= 0xFE; trail++) {
        if (trail == 0x7F) continue;
        final rune = table[_index(lead, trail)];
        map.putIfAbsent(rune, () => (lead << 8) | trail);
      }
    }
    return map;
  }

  static int _index(int lead, int trail) {
    final trailIndex = trail < 0x7F ? trail - 0x40 : trail - 0x41;
    return (lead - 0x81) * 190 + trailIndex;
  }
}
