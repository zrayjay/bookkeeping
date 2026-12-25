class AssistantProfile {
  const AssistantProfile({required this.name});

  static const defaultName = '小账';
  static const maxLength = 12;
  static const defaults = AssistantProfile(name: defaultName);

  final String name;
}
