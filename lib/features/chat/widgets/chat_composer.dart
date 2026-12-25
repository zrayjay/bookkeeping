import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/widgets/loading/inline_loading.dart';
import '../../../domain/chat/entities/chat_faq.dart';

class ChatComposer extends StatelessWidget {
  const ChatComposer({
    super.key,
    required this.input,
    required this.focusNode,
    required this.faqs,
    required this.imagePaths,
    required this.sending,
    required this.attachOpen,
    required this.error,
    required this.onSend,
    required this.onToggleAttach,
    required this.onPickGallery,
    required this.onPickCamera,
    required this.onRemoveImage,
    required this.onFaqSelected,
  });

  final TextEditingController input;
  final FocusNode focusNode;
  final List<ChatFaq> faqs;
  final List<String> imagePaths;
  final bool sending;
  final bool attachOpen;
  final String? error;
  final VoidCallback onSend;
  final VoidCallback onToggleAttach;
  final VoidCallback onPickGallery;
  final VoidCallback onPickCamera;
  final ValueChanged<int> onRemoveImage;
  final ValueChanged<ChatFaq> onFaqSelected;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([focusNode, input]),
      builder: (context, _) => _buildComposer(context),
    );
  }

  Widget _buildComposer(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                error!,
                style: const TextStyle(color: AppTheme.expense, fontSize: 12),
              ),
            ),
          ),
        if (imagePaths.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 56,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: imagePaths.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final path = imagePaths[index];
                      return Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.file(
                              File(path),
                              width: 56,
                              height: 56,
                              cacheWidth: 112,
                              cacheHeight: 112,
                              fit: BoxFit.cover,
                            ),
                          ),
                          Positioned(
                            right: 0,
                            top: 0,
                            child: InkWell(
                              onTap: sending ? null : () => onRemoveImage(index),
                              child: const CircleAvatar(
                                radius: 10,
                                backgroundColor: Color(0xCC101828),
                                child: Icon(
                                  Icons.close_rounded,
                                  size: 12,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  imagePaths.length == 1
                      ? '已选择图片，发送后会识别并记账'
                      : '已选择 ${imagePaths.length} 张图片，发送后会识别并记账',
                  style: const TextStyle(color: AppTheme.secondary, fontSize: 12),
                ),
              ],
            ),
          ),
        if (faqs.isNotEmpty)
          _FaqTagBar(
            faqs: faqs,
            enabled: !sending,
            onSelected: onFaqSelected,
          ),
        SafeArea(
          top: false,
          bottom: !attachOpen,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 8, 8),
            child: _ComposerInputRow(
              input: input,
              focusNode: focusNode,
              sending: sending,
              canSend: !sending &&
                  (input.text.trim().isNotEmpty || imagePaths.isNotEmpty),
              onSend: onSend,
              onToggleAttach: onToggleAttach,
            ),
          ),
        ),
        if (attachOpen)
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
              child: Row(
                children: [
                  Expanded(
                    child: _AttachAction(
                      icon: Icons.photo_library_rounded,
                      label: '照片',
                      subtitle: '从相册选择账单',
                      tint: AppTheme.primary,
                      well: AppTheme.primarySoft,
                      onTap: sending ? null : onPickGallery,
                    ),
                  ),
                  Expanded(
                    child: _AttachAction(
                      icon: Icons.photo_camera_rounded,
                      label: '拍摄',
                      subtitle: '拍下账单后识别',
                      tint: AppTheme.income,
                      well: const Color(0xFFE7F7F1),
                      onTap: sending ? null : onPickCamera,
                    ),
                  ),
                  const Expanded(child: SizedBox.shrink()),
                  const Expanded(child: SizedBox.shrink()),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _ComposerInputRow extends StatefulWidget {
  const _ComposerInputRow({
    required this.input,
    required this.focusNode,
    required this.sending,
    required this.canSend,
    required this.onSend,
    required this.onToggleAttach,
  });

  final TextEditingController input;
  final FocusNode focusNode;
  final bool sending;
  final bool canSend;
  final VoidCallback onSend;
  final VoidCallback onToggleAttach;

  @override
  State<_ComposerInputRow> createState() => _ComposerInputRowState();
}

class _ComposerInputRowState extends State<_ComposerInputRow> {
  final _fieldKey = GlobalKey();
  bool _grown = false;

  @override
  void initState() {
    super.initState();
    widget.input.addListener(_scheduleMeasure);
  }

  @override
  void didUpdateWidget(covariant _ComposerInputRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.input != widget.input) {
      oldWidget.input.removeListener(_scheduleMeasure);
      widget.input.addListener(_scheduleMeasure);
    }
    _scheduleMeasure();
  }

  @override
  void dispose() {
    widget.input.removeListener(_scheduleMeasure);
    super.dispose();
  }

  void _scheduleMeasure() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  void _measure() {
    if (!mounted) return;
    final box = _fieldKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final grown = box.size.height > 46;
    if (grown != _grown) {
      setState(() => _grown = grown);
    }
  }

  @override
  Widget build(BuildContext context) {
    _scheduleMeasure();
    return Row(
      crossAxisAlignment:
          _grown ? CrossAxisAlignment.end : CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Focus(
            onKeyEvent: (node, event) {
              if (widget.sending) return KeyEventResult.ignored;
              final enter = event.logicalKey == LogicalKeyboardKey.enter ||
                  event.logicalKey == LogicalKeyboardKey.numpadEnter;
              if (event is KeyDownEvent &&
                  enter &&
                  !HardwareKeyboard.instance.isShiftPressed) {
                widget.onSend();
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: TextField(
              key: _fieldKey,
              controller: widget.input,
              focusNode: widget.focusNode,
              enabled: !widget.sending,
              minLines: 1,
              maxLines: 5,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => widget.onSend(),
              style: const TextStyle(fontSize: 14, height: 1.25),
              decoration: InputDecoration(
                isDense: true,
                hintText: '查账、记账，或描述这一笔',
                hintStyle: const TextStyle(
                  fontSize: 14,
                  color: AppTheme.muted,
                ),
                fillColor: AppTheme.canvas,
                contentPadding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: AppTheme.line),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: AppTheme.line),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(
                    color: AppTheme.primary,
                    width: 1.4,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 4),
        SizedBox(
          width: 40,
          height: 40,
          child: widget.sending
              ? const Center(
                  child: InlineLoading(size: InlineLoadingSize.small),
                )
              : IconButton(
                  tooltip: '发送',
                  padding: EdgeInsets.zero,
                  onPressed: widget.canSend ? widget.onSend : null,
                  icon: DecoratedBox(
                    decoration: BoxDecoration(
                      color: widget.canSend
                          ? AppTheme.primary
                          : AppTheme.primary.withValues(alpha: 0.35),
                      shape: BoxShape.circle,
                    ),
                    child: const SizedBox(
                      width: 32,
                      height: 32,
                      child: Icon(
                        Icons.arrow_upward_rounded,
                        size: 18,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
        ),
        SizedBox(
          width: 44,
          height: 44,
          child: IconButton(
            tooltip: '更多功能',
            padding: EdgeInsets.zero,
            onPressed: widget.sending ? null : widget.onToggleAttach,
            icon: const _WeChatPlusIcon(),
          ),
        ),
      ],
    );
  }
}

class _WeChatPlusIcon extends StatelessWidget {
  const _WeChatPlusIcon();

  @override
  Widget build(BuildContext context) {
    return const CustomPaint(
      size: Size.square(28),
      painter: _WeChatPlusPainter(),
    );
  }
}

class _WeChatPlusPainter extends CustomPainter {
  const _WeChatPlusPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppTheme.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    final center = Offset(size.width / 2, size.height / 2);
    canvas.drawCircle(center, size.width / 2 - 1.2, paint);
    const arm = 6.2;
    canvas.drawLine(
      Offset(center.dx - arm, center.dy),
      Offset(center.dx + arm, center.dy),
      paint,
    );
    canvas.drawLine(
      Offset(center.dx, center.dy - arm),
      Offset(center.dx, center.dy + arm),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _WeChatPlusPainter oldDelegate) => false;
}

class _AttachAction extends StatelessWidget {
  const _AttachAction({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.tint,
    required this.well,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String subtitle;
  final Color tint;
  final Color well;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: '$label，$subtitle',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: enabled ? well : AppTheme.chip,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  icon,
                  size: 24,
                  color: enabled ? tint : AppTheme.muted,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: enabled ? AppTheme.ink : AppTheme.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FaqTagBar extends StatelessWidget {
  const _FaqTagBar({
    required this.faqs,
    required this.enabled,
    required this.onSelected,
  });

  final List<ChatFaq> faqs;
  final bool enabled;
  final ValueChanged<ChatFaq> onSelected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: ListView.separated(
        key: ValueKey(faqs.map((item) => '${item.id}:${item.text}').join('|')),
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
        itemCount: faqs.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final faq = faqs[index];
          return ActionChip(
            onPressed: enabled ? () => onSelected(faq) : null,
            backgroundColor: AppTheme.canvas,
            side: const BorderSide(color: AppTheme.line),
            label: Text(
              faq.text,
              style: TextStyle(
                fontSize: 12,
                color: enabled ? AppTheme.ink : AppTheme.muted,
                fontWeight: FontWeight.w600,
              ),
            ),
          );
        },
      ),
    );
  }
}
