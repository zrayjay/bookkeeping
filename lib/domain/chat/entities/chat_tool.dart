class ChatToolSpec {
  const ChatToolSpec({
    required this.name,
    required this.description,
    required this.parameters,
    required this.skillId,
    this.title = '',
  });

  final String name;
  final String title;
  final String description;
  final Map<String, dynamic> parameters;
  final String skillId;

  String get label => title.isEmpty ? name : title;
}

class ChatToolCall {
  const ChatToolCall({
    required this.id,
    required this.name,
    required this.arguments,
  });

  final String id;
  final String name;
  final String arguments;
}
