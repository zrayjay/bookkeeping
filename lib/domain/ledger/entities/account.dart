class Account {
  const Account({
    required this.id,
    required this.name,
    required this.sortOrder,
    this.iconKey = '',
  });

  final String id;
  final String name;
  final int sortOrder;
  final String iconKey;
}
