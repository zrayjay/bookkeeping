import 'package:flutter/material.dart';

import 'loading_theme.dart';

enum InlineLoadingSize { small, medium, large }

class InlineLoading extends StatefulWidget {
  const InlineLoading({
    super.key,
    this.size = InlineLoadingSize.medium,
    this.color,
    this.enabled = true,
  });

  final InlineLoadingSize size;
  final Color? color;
  final bool enabled;

  @override
  State<InlineLoading> createState() => _InlineLoadingState();
}

class _InlineLoadingState extends State<InlineLoading> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: LoadingTheme.pulse);
    if (widget.enabled) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant InlineLoading oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.enabled && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = LoadingTheme.of(context);
    final color = widget.color ?? theme.primary;
    final dot = switch (widget.size) {
      InlineLoadingSize.small => 5.0,
      InlineLoadingSize.medium => 6.0,
      InlineLoadingSize.large => 7.0,
    };
    final gap = switch (widget.size) {
      InlineLoadingSize.small => 4.0,
      InlineLoadingSize.medium => 5.0,
      InlineLoadingSize.large => 6.0,
    };

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) SizedBox(width: gap),
              Opacity(
                opacity: _dotOpacity(i),
                child: Container(
                  width: dot,
                  height: dot,
                  decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  double _dotOpacity(int index) {
    final t = (_controller.value + index * 0.18) % 1.0;
    final wave = t < 0.5 ? t * 2 : (1 - t) * 2;
    return 0.28 + wave * 0.72;
  }
}

class InlineLoadingLabel extends StatelessWidget {
  const InlineLoadingLabel({
    super.key,
    required this.label,
    this.color,
    this.enabled = true,
  });

  final String label;
  final Color? color;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = LoadingTheme.of(context);
    final resolved = color ?? theme.secondary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        InlineLoading(size: InlineLoadingSize.small, color: resolved, enabled: enabled),
        const SizedBox(width: 8),
        Text(label, style: TextStyle(fontSize: 13, color: resolved, fontWeight: FontWeight.w600)),
      ],
    );
  }
}
