import 'dart:io';

import 'package:bookkeeping/features/settings/license_document.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('license markdown becomes readable blocks', () {
    final source = File('LICENSE').readAsStringSync();
    final blocks = parseLicenseDocument(source);

    expect(blocks.first.kind, LicenseBlockKind.notice);
    expect(blocks.first.text, contains('Copyright 2026 zrayjay'));
    expect(blocks.any((block) => block.kind == LicenseBlockKind.title && block.text == 'PolyForm Noncommercial License 1.0.0'), isTrue);
    expect(blocks.any((block) => block.kind == LicenseBlockKind.heading && block.text == 'Definitions'), isTrue);
    expect(blocks.any((block) => block.text.contains('## ')), isFalse);
    expect(
      blocks.any((block) => block.text.contains('is the individual or entity offering these terms')),
      isTrue,
    );

    final definition = blocks.firstWhere(
      (block) => block.text.contains('**licensor**') && block.text.contains('offering these terms'),
    );
    final parts = parseLicenseInline(definition.text);
    expect(parts.any((part) => part.text == 'licensor' && part.bold), isTrue);
    expect(parts.any((part) => part.text.contains('**')), isFalse);
  });
}
