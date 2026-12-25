enum LicenseBlockKind { notice, title, heading, paragraph, quote }

class LicenseBlock {
  const LicenseBlock(this.kind, this.text);

  final LicenseBlockKind kind;
  final String text;
}

List<LicenseBlock> parseLicenseDocument(String source) {
  final blocks = <LicenseBlock>[];
  final paragraph = <String>[];

  void flush() {
    if (paragraph.isEmpty) return;
    blocks.add(LicenseBlock(LicenseBlockKind.paragraph, paragraph.join(' ')));
    paragraph.clear();
  }

  for (final raw in source.split('\n')) {
    final line = raw.trimRight();
    if (line.trim().isEmpty) {
      flush();
      continue;
    }
    if (line.startsWith('# ')) {
      flush();
      blocks.add(LicenseBlock(LicenseBlockKind.title, line.substring(2).trim()));
      continue;
    }
    if (line.startsWith('## ')) {
      flush();
      blocks.add(LicenseBlock(LicenseBlockKind.heading, line.substring(3).trim()));
      continue;
    }
    if (line.startsWith('> ')) {
      flush();
      blocks.add(LicenseBlock(LicenseBlockKind.quote, line.substring(2).trim()));
      continue;
    }
    if (line.startsWith('Required Notice:')) {
      flush();
      blocks.add(LicenseBlock(LicenseBlockKind.notice, line.trim()));
      continue;
    }
    paragraph.add(line.trim());
  }
  flush();
  return blocks;
}

final _inlinePattern = RegExp(
  r'\*\*\*(.+?)\*\*\*|\*\*(.+?)\*\*|`([^`]+)`|\[([^\]]+)\]\([^)]+\)|<(https?:[^>]+)>',
);

List<LicenseInline> parseLicenseInline(String text) {
  final parts = <LicenseInline>[];
  var start = 0;
  for (final match in _inlinePattern.allMatches(text)) {
    if (match.start > start) {
      parts.add(LicenseInline(text.substring(start, match.start)));
    }
    if (match.group(1) != null) {
      parts.add(LicenseInline(match.group(1)!, bold: true));
    } else if (match.group(2) != null) {
      parts.add(LicenseInline(match.group(2)!, bold: true));
    } else if (match.group(3) != null) {
      parts.add(LicenseInline(match.group(3)!, code: true));
    } else if (match.group(4) != null) {
      parts.add(LicenseInline(match.group(4)!));
    } else if (match.group(5) != null) {
      parts.add(LicenseInline(match.group(5)!, link: true));
    }
    start = match.end;
  }
  if (start < text.length) {
    parts.add(LicenseInline(text.substring(start)));
  }
  return parts;
}

class LicenseInline {
  const LicenseInline(
    this.text, {
    this.bold = false,
    this.code = false,
    this.link = false,
  });

  final String text;
  final bool bold;
  final bool code;
  final bool link;
}
