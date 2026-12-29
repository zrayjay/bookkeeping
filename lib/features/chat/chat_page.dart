import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../app/di/providers.dart';
import '../../app/ledger_csv_share.dart';
import '../../app/theme/app_theme.dart';
import '../../app/widgets/app_overlays.dart';
import '../../app/widgets/app_toast.dart';
import '../../app/widgets/privacy_toggle_button.dart';
import '../../domain/chat/entities/assistant_profile.dart';
import '../../domain/chat/entities/chat_faq.dart';
import '../../domain/chat/entities/chat_skill.dart';
import 'assistant_avatar.dart';
import 'assistant_profile_page.dart';
import 'chat_faqs_page.dart';
import 'chat_session.dart';
import 'chat_skills_page.dart';
import 'widgets/chat_composer.dart';
import 'widgets/chat_transcript.dart';

class ChatPage extends ConsumerStatefulWidget {
  const ChatPage({super.key});

  @override
  ConsumerState<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends ConsumerState<ChatPage>
    with WidgetsBindingObserver {
  final _input = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  late final ChatSession _session;
  double _composerHeight = 148;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _session = ChatSession(
      historyStore: ref.read(chatHistoryStoreProvider),
      chat: ref.read(chatWithLedgerProvider),
      onLedgerMutated: () => ref.read(ledgerTickProvider.notifier).bump(),
      onSettingsMutated: () {
        ref.read(chatFaqTickProvider.notifier).bump();
        ref.read(assistantProfileTickProvider.notifier).bump();
        ref.read(ledgerTickProvider.notifier).bump();
      },
      onExport: (exported) async {
        if (!mounted) return;
        try {
          await shareLedgerCsvFile(
            context: context,
            exporter: ref.read(exportLedgerCsvProvider),
            bytes: exported.bytes,
            fileName: exported.fileName,
          );
        } catch (_) {
          if (!mounted) return;
          showAppToast(context, '导出流水失败', tone: AppToastTone.error);
        }
      },
    )..bindInput(_input);
    _session.transcriptTick.addListener(_onTranscriptChanged);
    _focus.addListener(_onFocusChanged);
    unawaited(_session.loadHistory());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _onComposerSizeChanged();
      _jumpToEnd(animated: false);
    });
  }

  @override
  void didChangeMetrics() {
    if (_focus.hasFocus) {
      _jumpToEnd(animated: false);
    }
  }

  void _onTranscriptChanged() {
    if (_session.messages.isNotEmpty) {
      _jumpToEnd();
    }
  }

  void _onFocusChanged() {
    if (!_focus.hasFocus) return;
    _session.closeAttach();
    _jumpToEnd();
  }

  Future<void> _pickImage(ImageSource source) async {
    await _session.pickImage(source);
    if (!mounted || _session.imagePaths.isEmpty) return;
    _focus.requestFocus();
  }

  bool _onChatScroll(ScrollNotification notification) {
    if (!_focus.hasFocus) return false;
    final dragged =
        notification is ScrollStartNotification &&
        notification.dragDetails != null;
    final userScrolling =
        notification is UserScrollNotification &&
        notification.direction != ScrollDirection.idle;
    if (dragged || userScrolling) {
      _focus.unfocus();
    }
    return false;
  }

  Future<void> _clearHistory() async {
    if (_session.sending || _session.messages.isEmpty) return;
    final confirmed = await showAppConfirmDialog(
      context: context,
      title: '清空聊天记录？',
      message: '会清掉本地保存的最近对话，不会改动账本。',
      confirmLabel: '清空',
      destructive: true,
    );
    if (confirmed != true || !mounted) return;
    await _session.clearHistory();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _session.transcriptTick.removeListener(_onTranscriptChanged);
    unawaited(_session.dispose());
    _focus
      ..removeListener(_onFocusChanged)
      ..dispose();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _jumpToEnd({bool animated = true, int tries = 0}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) {
        if (tries < 20) {
          _jumpToEnd(animated: animated, tries: tries + 1);
        }
        return;
      }
      final target = _scroll.position.maxScrollExtent;
      if (animated) {
        _scroll.animateTo(
          target,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        );
      } else {
        _scroll.jumpTo(target);
      }
    });
  }

  void _onComposerSizeChanged() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final height = _composerBoxHeight();
      if (height == null || (height - _composerHeight).abs() < 0.5) return;
      setState(() => _composerHeight = height);
      if (_session.messages.isNotEmpty) {
        _jumpToEnd(animated: false);
      }
    });
  }

  double? _composerBoxHeight() {
    final box = _composerKey.currentContext?.findRenderObject() as RenderBox?;
    return box?.size.height;
  }

  final _composerKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(modelSettingsProvider).asData?.value;
    final modelName = settings?.model.trim() ?? '';
    final skills =
        ref.watch(enabledChatSkillsProvider).asData?.value ??
        const <ChatSkill>[];
    final faqs = ref.watch(chatFaqsProvider).asData?.value ?? const <ChatFaq>[];
    final assistantName =
        ref.watch(assistantProfileProvider).asData?.value.name ??
        AssistantProfile.defaultName;
    return Scaffold(
      backgroundColor: AppTheme.canvas,
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        title: InkWell(
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const AssistantProfilePage(),
              ),
            );
          },
          child: Row(
            children: [
              const AssistantAvatar(size: 28),
              const SizedBox(width: 8),
              Flexible(
                child: Text(assistantName, overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
        ),
        actions: [
          const PrivacyToggleButton(key: Key('chat-privacy-toggle')),
          if (modelName.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Center(
                child: Text(
                  modelName,
                  style: const TextStyle(fontSize: 11, color: AppTheme.muted),
                ),
              ),
            ),
          ListenableBuilder(
            listenable: _session.transcriptTick,
            builder: (context, _) {
              return IconButton(
                tooltip: '清空聊天',
                onPressed: _session.sending || _session.messages.isEmpty
                    ? null
                    : _clearHistory,
                icon: const Icon(Icons.delete_outline_rounded),
              );
            },
          ),
          IconButton(
            tooltip: '常见问题',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const ChatFaqsPage()),
              );
            },
            icon: const Icon(Icons.help_outline_rounded),
          ),
          IconButton(
            tooltip: 'AI 技能',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const ChatSkillsPage()),
              );
            },
            icon: const Icon(Icons.extension_outlined),
          ),
        ],
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: NotificationListener<ScrollNotification>(
              onNotification: _onChatScroll,
              child: RepaintBoundary(
                child: ChatTranscript(
                  session: _session,
                  scroll: _scroll,
                  skills: skills,
                  assistantName: assistantName,
                  bottomInset: _composerHeight,
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: NotificationListener<SizeChangedLayoutNotification>(
                onNotification: (_) {
                  _onComposerSizeChanged();
                  return true;
                },
                child: SizeChangedLayoutNotifier(
                  child: RepaintBoundary(
                    child: ClipRect(
                      key: _composerKey,
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                        child: DecoratedBox(
                          decoration: const BoxDecoration(
                            color: Color(0xB8FFFFFF),
                            border: Border(
                              top: BorderSide(color: Color(0x99FFFFFF)),
                            ),
                          ),
                          child: ListenableBuilder(
                            listenable: _session.composerTick,
                            builder: (context, _) {
                              return ChatComposer(
                                input: _input,
                                focusNode: _focus,
                                faqs: faqs,
                                imagePaths: _session.imagePaths,
                                sending: _session.sending,
                                attachOpen: _session.attachOpen,
                                error: _session.error,
                                onSend: () => unawaited(_session.send()),
                                onToggleAttach: () {
                                  _focus.unfocus();
                                  _session.toggleAttach();
                                },
                                onPickGallery: () =>
                                    unawaited(_pickImage(ImageSource.gallery)),
                                onPickCamera: () =>
                                    unawaited(_pickImage(ImageSource.camera)),
                                onRemoveImage: _session.removeImage,
                                onFaqSelected: (faq) =>
                                    unawaited(_session.send(preset: faq.text)),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
