String redactLogText(String input) {
  var text = input;
  text = text.replaceAll(RegExp(r'Bearer\s+\S+', caseSensitive: false), 'Bearer ***');
  text = text.replaceAllMapped(
    RegExp(r'(api[_-]?key|authorization|token)\s*[:=]\s*([^\s,;]+)', caseSensitive: false),
    (match) => '${match[1]}=***',
  );
  text = text.replaceAll(RegExp(r'sk-[A-Za-z0-9_\-]{8,}'), 'sk-***');
  return text;
}
