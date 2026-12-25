import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/di/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../core/widgets/loading/button_loading.dart';
import '../../core/widgets/loading/inline_loading.dart';
import '../../domain/chat/entities/assistant_profile.dart';
import 'assistant_avatar.dart';

class AssistantProfilePage extends ConsumerStatefulWidget {
  const AssistantProfilePage({super.key});

  @override
  ConsumerState<AssistantProfilePage> createState() => _AssistantProfilePageState();
}

class _AssistantProfilePageState extends ConsumerState<AssistantProfilePage> {
  final _name = TextEditingController();
  bool _ready = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final profile = await ref.read(assistantProfileStoreProvider).load();
    if (!mounted) return;
    setState(() {
      _name.text = profile.name;
      _ready = true;
    });
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final result = await ref.read(saveAssistantNameProvider).call(_name.text);
    if (!mounted) return;
    if (result.isFailure) {
      setState(() {
        _saving = false;
        _error = result.failure.message;
      });
      return;
    }
    ref.read(assistantProfileTickProvider.notifier).bump();
    Navigator.pop(context);
  }

  Future<void> _reset() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    await ref.read(resetAssistantNameProvider).call();
    if (!mounted) return;
    ref.read(assistantProfileTickProvider.notifier).bump();
    setState(() {
      _name.text = AssistantProfile.defaultName;
      _saving = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.canvas,
      appBar: AppBar(title: const Text('助手资料')),
      body: !_ready
          ? const Center(child: InlineLoading())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
              children: [
                const Center(child: AssistantAvatar(size: 88)),
                const SizedBox(height: 12),
                const Text(
                  '给记账助手起个名字，聊天和入口都会用这个名字。',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppTheme.secondary, height: 1.4),
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: _name,
                  maxLength: AssistantProfile.maxLength,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _save(),
                  decoration: const InputDecoration(
                    labelText: '助手名字',
                    hintText: AssistantProfile.defaultName,
                    counterText: '',
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(_error!, style: const TextStyle(color: AppTheme.expense)),
                ],
                const SizedBox(height: 20),
                AppButton(
                  label: '保存',
                  filled: true,
                  expand: true,
                  loading: _saving,
                  onPressed: _saving ? null : _save,
                ),
                const SizedBox(height: 10),
                AppButton(
                  label: '恢复默认名字',
                  outlined: true,
                  expand: true,
                  onPressed: _saving ? null : _reset,
                ),
              ],
            ),
    );
  }
}
