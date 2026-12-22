class RecognizedText {
  const RecognizedText({
    required this.fullText,
    required this.lines,
  });

  final String fullText;
  final List<String> lines;
}
