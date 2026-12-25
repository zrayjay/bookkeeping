class ChatFaq {
  const ChatFaq({
    required this.id,
    required this.text,
    required this.sortOrder,
  });

  final String id;
  final String text;
  final int sortOrder;

  static const maxLength = 40;

  static const defaults = <ChatFaq>[
    ChatFaq(id: 'faq_month_spend', text: '这个月花了多少', sortOrder: 1),
    ChatFaq(id: 'faq_month_compare', text: '这个月比上个月花得多吗', sortOrder: 2),
    ChatFaq(id: 'faq_assets', text: '现在总资产多少', sortOrder: 3),
    ChatFaq(id: 'faq_budget', text: '本月预算还剩多少', sortOrder: 4),
    ChatFaq(id: 'faq_recent', text: '最近有哪些流水', sortOrder: 5),
    ChatFaq(id: 'faq_drafts', text: '有哪些待确认账单', sortOrder: 6),
  ];
}
