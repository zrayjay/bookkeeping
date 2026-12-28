import '../../../domain/ledger/entities/ledger_transaction.dart';

class LedgerSelection {
  bool active = false;
  final Set<String> ids = <String>{};

  int get count => ids.length;

  void enter() {
    active = true;
  }

  void exit() {
    active = false;
    ids.clear();
  }

  void toggle(String id) {
    if (!ids.add(id)) {
      ids.remove(id);
    }
  }

  void selectAll(Iterable<String> nextIds) {
    ids
      ..clear()
      ..addAll(nextIds);
  }

  void retainVisible(Set<String> visibleIds) {
    ids.removeWhere((id) => !visibleIds.contains(id));
  }

  bool contains(String id) => ids.contains(id);

  List<LedgerTransaction> selectedOf(List<LedgerTransaction> items) {
    return [for (final item in items) if (ids.contains(item.id)) item];
  }
}
