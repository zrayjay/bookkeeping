import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/app_overlay_colors.dart';
import '../theme/app_theme.dart';

enum AppToastTone { info, success, error }

OverlayEntry? _toastEntry;

void showAppToast(
  BuildContext context,
  String message, {
  AppToastTone tone = AppToastTone.info,
  String? actionLabel,
  VoidCallback? onAction,
  Duration? duration,
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null || message.trim().isEmpty) {
    return;
  }
  hideAppToast();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (context) => _AppToastBanner(
      message: message,
      tone: tone,
      actionLabel: actionLabel,
      onAction: onAction,
      duration: duration,
      onDismissed: () {
        if (_toastEntry == entry) {
          hideAppToast();
        }
      },
    ),
  );
  _toastEntry = entry;
  overlay.insert(entry);
}

void hideAppToast() {
  _toastEntry?.remove();
  _toastEntry = null;
}

class _AppToastBanner extends StatefulWidget {
  const _AppToastBanner({
    required this.message,
    required this.tone,
    required this.onDismissed,
    this.actionLabel,
    this.onAction,
    this.duration,
  });

  final String message;
  final AppToastTone tone;
  final VoidCallback onDismissed;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Duration? duration;

  @override
  State<_AppToastBanner> createState() => _AppToastBannerState();
}

class _AppToastBannerState extends State<_AppToastBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<Offset> _offset;
  late final Animation<double> _opacity;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
      reverseDuration: const Duration(milliseconds: 180),
    );
    _offset = Tween<Offset>(
      begin: const Offset(0, -0.18),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
    _opacity = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _controller.forward();
    _timer = Timer(
      widget.duration ??
          Duration(milliseconds: widget.tone == AppToastTone.error ? 3200 : 2400),
      _dismiss,
    );
  }

  Future<void> _dismiss() async {
    if (!mounted) {
      widget.onDismissed();
      return;
    }
    await _controller.reverse();
    if (mounted) {
      widget.onDismissed();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppOverlayColors.of(context);
    final accent = switch (widget.tone) {
      AppToastTone.success => AppTheme.income,
      AppToastTone.error => colors.danger,
      AppToastTone.info => colors.primary,
    };
    final icon = switch (widget.tone) {
      AppToastTone.success => Icons.check_circle_rounded,
      AppToastTone.error => Icons.error_rounded,
      AppToastTone.info => Icons.info_rounded,
    };
    final top = MediaQuery.paddingOf(context).top + 10;
    return Positioned(
      top: top,
      left: 16,
      right: 16,
      child: SlideTransition(
        position: _offset,
        child: FadeTransition(
          opacity: _opacity,
          child: Material(
            color: Colors.transparent,
            child: Semantics(
              liveRegion: true,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: colors.line),
                  boxShadow: AppTheme.cardShadow,
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
                  child: Row(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(icon, size: 18, color: accent),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          widget.message,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.35,
                            fontWeight: FontWeight.w600,
                            color: colors.ink,
                          ),
                        ),
                      ),
                      if (widget.actionLabel != null && widget.onAction != null)
                        TextButton(
                          onPressed: () {
                            widget.onAction!();
                            _dismiss();
                          },
                          child: Text(widget.actionLabel!),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
