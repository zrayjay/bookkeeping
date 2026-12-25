import 'package:uuid/uuid.dart';

import '../../core/error/app_failure.dart';
import '../../core/result/result.dart';
import '../../domain/chat/entities/chat_faq.dart';
import '../../domain/chat/ports/chat_faq_store.dart';

class SaveChatFaq {
  SaveChatFaq(this._store, {Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  final ChatFaqStore _store;
  final Uuid _uuid;

  Future<Result<ChatFaq>> call({
    String? id,
    required String text,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return const Failure(AppFailure(FailureCode.invalidEntry, '请填写常见问题'));
    }
    if (trimmed.length > ChatFaq.maxLength) {
      return const Failure(AppFailure(FailureCode.invalidEntry, '常见问题最多 40 个字'));
    }
    final faqs = await _store.load();
    if (faqs.any((item) => item.text == trimmed && item.id != id)) {
      return const Failure(AppFailure(FailureCode.invalidEntry, '已有相同的常见问题'));
    }
    if (id == null) {
      final created = ChatFaq(
        id: 'faq_${_uuid.v4()}',
        text: trimmed,
        sortOrder: faqs.isEmpty ? 1 : faqs.map((item) => item.sortOrder).reduce((a, b) => a > b ? a : b) + 1,
      );
      await _store.save([...faqs, created]);
      return Success(created);
    }
    final index = faqs.indexWhere((item) => item.id == id);
    if (index < 0) {
      return const Failure(AppFailure(FailureCode.notFound, '这条常见问题不存在'));
    }
    final updated = ChatFaq(id: id, text: trimmed, sortOrder: faqs[index].sortOrder);
    final next = [...faqs]..[index] = updated;
    await _store.save(next);
    return Success(updated);
  }
}

class DeleteChatFaq {
  DeleteChatFaq(this._store);

  final ChatFaqStore _store;

  Future<Result<void>> call(String id) async {
    final faqs = await _store.load();
    if (faqs.every((item) => item.id != id)) {
      return const Failure(AppFailure(FailureCode.notFound, '这条常见问题不存在'));
    }
    await _store.save([
      for (final faq in faqs)
        if (faq.id != id) faq,
    ]);
    return const Success(null);
  }
}

class ReorderChatFaqs {
  ReorderChatFaqs(this._store);

  final ChatFaqStore _store;

  Future<Result<void>> call(List<String> orderedIds) async {
    final faqs = await _store.load();
    if (orderedIds.length != faqs.length || orderedIds.toSet().length != orderedIds.length) {
      return const Failure(AppFailure(FailureCode.invalidEntry, '常见问题排序无效'));
    }
    final byId = {for (final item in faqs) item.id: item};
    if (orderedIds.any((id) => !byId.containsKey(id))) {
      return const Failure(AppFailure(FailureCode.invalidEntry, '常见问题排序无效'));
    }
    await _store.save([
      for (var i = 0; i < orderedIds.length; i++)
        ChatFaq(id: orderedIds[i], text: byId[orderedIds[i]]!.text, sortOrder: i + 1),
    ]);
    return const Success(null);
  }
}

class ResetChatFaqs {
  ResetChatFaqs(this._store);

  final ChatFaqStore _store;

  Future<void> call() => _store.save(ChatFaq.defaults);
}
