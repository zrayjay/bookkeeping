import '../../core/error/app_failure.dart';
import '../../core/result/result.dart';
import '../../domain/chat/entities/assistant_profile.dart';
import '../../domain/chat/ports/assistant_profile_store.dart';

class SaveAssistantName {
  SaveAssistantName(this._store);

  final AssistantProfileStore _store;

  Future<Result<AssistantProfile>> call(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return const Failure(AppFailure(FailureCode.invalidEntry, '请填写助手名字'));
    }
    if (trimmed.length > AssistantProfile.maxLength) {
      return const Failure(AppFailure(FailureCode.invalidEntry, '助手名字最多 12 个字'));
    }
    final profile = AssistantProfile(name: trimmed);
    await _store.save(profile);
    return Success(profile);
  }
}

class ResetAssistantName {
  ResetAssistantName(this._store);

  final AssistantProfileStore _store;

  Future<AssistantProfile> call() async {
    await _store.save(AssistantProfile.defaults);
    return AssistantProfile.defaults;
  }
}
