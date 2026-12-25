class ChatHistoryLimits {
  static const maxMessages = 60;
  static const maxBytes = 256 * 1024;
  static const maxContentChars = 2000;
  static const maxCategories = 5;
  static const maxTransactions = 4;
  static const maxAssetItems = 12;
  static const maxTrendPoints = 12;
  static const maxShareItems = 8;
  static const maxAnnualMonths = 12;
  static const maxUsedTools = 8;
  static const maxDraftRawTextChars = 200;
  static const modelContextMessages = 16;
  static const modelContextChars = 8000;
  static const ttl = Duration(hours: 24);
}
