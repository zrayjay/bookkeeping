import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'loading_theme.dart';

enum _RefreshPhase { idle, drag, armed, refreshing, success, failure }

class AppRefresh extends StatefulWidget {
  const AppRefresh({
    super.key,
    required this.onRefresh,
    required this.child,
  });

  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  State<AppRefresh> createState() => _AppRefreshState();
}

class _AppRefreshState extends State<AppRefresh> with TickerProviderStateMixin {
  static const _trigger = 72.0;
  static const _maxDrag = 112.0;
  static const _hold = 78.0;
  static const _timeout = Duration(seconds: 12);

  late final AnimationController _spin;
  late final AnimationController _settle;
  _RefreshPhase _phase = _RefreshPhase.idle;
  double _drag = 0;
  double _from = 0;
  bool _dragging = false;
  bool _armedHaptic = false;
  bool _collapsing = false;

  bool get _reduceMotion => MediaQuery.disableAnimationsOf(context);

  double get _reveal {
    if (_collapsing) return _drag;
    switch (_phase) {
      case _RefreshPhase.idle:
        return 0;
      case _RefreshPhase.drag:
      case _RefreshPhase.armed:
        return _drag;
      case _RefreshPhase.refreshing:
      case _RefreshPhase.success:
      case _RefreshPhase.failure:
        return _hold;
    }
  }

  @override
  void initState() {
    super.initState();
    _spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
    _settle = AnimationController(vsync: this, duration: const Duration(milliseconds: 240))
      ..addListener(() {
        setState(() {
          _drag = _from * (1 - Curves.easeOutCubic.transform(_settle.value));
        });
      });
  }

  @override
  void dispose() {
    _spin.dispose();
    _settle.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;
    if (_phase == _RefreshPhase.refreshing ||
        _phase == _RefreshPhase.success ||
        _phase == _RefreshPhase.failure) {
      return false;
    }

    if (notification is ScrollStartNotification && notification.dragDetails != null) {
      _dragging = notification.metrics.pixels <= 0.5;
      _armedHaptic = false;
    }

    if (!_dragging) return false;

    if (notification is OverscrollNotification &&
        notification.dragDetails != null &&
        notification.overscroll < 0 &&
        notification.metrics.pixels <= 0.5) {
      _applyDrag(_drag - notification.overscroll);
    }

    if (notification is ScrollUpdateNotification &&
        notification.dragDetails != null &&
        notification.metrics.pixels < 0) {
      _applyDrag(-notification.metrics.pixels);
    }

    if (notification is ScrollUpdateNotification &&
        notification.dragDetails != null &&
        notification.metrics.pixels > 0 &&
        _drag > 0) {
      _applyDrag(0);
    }

    if (notification is ScrollEndNotification) {
      _dragging = false;
      unawaited(_release());
    }
    return false;
  }

  void _applyDrag(double value) {
    final next = value.clamp(0.0, _maxDrag);
    final armed = next >= _trigger;
    if (armed && !_armedHaptic) {
      _armedHaptic = true;
      HapticFeedback.selectionClick();
    }
    if (!armed) _armedHaptic = false;
    setState(() {
      _drag = next;
      _phase = next <= 0
          ? _RefreshPhase.idle
          : armed
              ? _RefreshPhase.armed
              : _RefreshPhase.drag;
    });
  }

  Future<void> _release() async {
    if (_phase == _RefreshPhase.armed) {
      await _runRefresh();
      return;
    }
    if (_drag > 0) {
      await _collapse();
    }
  }

  Future<void> _runRefresh() async {
    setState(() {
      _phase = _RefreshPhase.refreshing;
      _drag = _hold;
    });
    if (!_reduceMotion) {
      unawaited(_spin.repeat());
    }
    var failed = false;
    final started = DateTime.now();
    try {
      await widget.onRefresh().timeout(_timeout);
    } catch (_) {
      failed = true;
    }
    final remain = LoadingTheme.minVisible - DateTime.now().difference(started);
    if (remain > Duration.zero) {
      await Future<void>.delayed(remain);
    }
    if (!mounted) return;
    _spin.stop();
    setState(() => _phase = failed ? _RefreshPhase.failure : _RefreshPhase.success);
    await Future<void>.delayed(Duration(milliseconds: failed ? 1100 : 780));
    if (!mounted) return;
    await _collapse();
  }

  Future<void> _collapse() async {
    _from = _reveal;
    if (_reduceMotion) {
      setState(() {
        _drag = 0;
        _collapsing = false;
        _phase = _RefreshPhase.idle;
      });
      return;
    }
    setState(() => _collapsing = true);
    _settle
      ..duration = const Duration(milliseconds: 240)
      ..reset();
    await _settle.forward();
    if (!mounted) return;
    setState(() {
      _drag = 0;
      _collapsing = false;
      _phase = _RefreshPhase.idle;
    });
  }

  @override
  Widget build(BuildContext context) {
    final reveal = _reveal;
    return ScrollConfiguration(
      behavior: const _NoGlowScrollBehavior(),
      child: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: Stack(
          children: [
            Transform.translate(
              offset: Offset(0, reveal),
              child: widget.child,
            ),
            if (reveal > 0)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: reveal,
                child: IgnorePointer(
                  child: _RefreshHeader(
                    phase: _phase,
                    progress: (_drag / _trigger).clamp(0.0, 1.0),
                    spin: _spin,
                    reduceMotion: _reduceMotion,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _RefreshHeader extends StatelessWidget {
  const _RefreshHeader({
    required this.phase,
    required this.progress,
    required this.spin,
    required this.reduceMotion,
  });

  final _RefreshPhase phase;
  final double progress;
  final Animation<double> spin;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    final theme = LoadingTheme.of(context);
    final label = switch (phase) {
      _RefreshPhase.armed => '释放立即刷新',
      _RefreshPhase.refreshing => '正在更新数据…',
      _RefreshPhase.success => '更新成功',
      _RefreshPhase.failure => '更新失败，请重试',
      _ => '下拉刷新',
    };
    final color = switch (phase) {
      _RefreshPhase.success => const Color(0xFF0E9F6E),
      _RefreshPhase.failure => theme.danger,
      _ => theme.primary,
    };
    final scale = 0.72 + 0.28 * progress;

    return Semantics(
      liveRegion: true,
      label: label,
      child: Opacity(
        opacity: (0.28 + 0.72 * progress).clamp(0.0, 1.0),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Transform.scale(
                  scale: phase == _RefreshPhase.armed ? 1.04 : scale,
                  child: SizedBox(
                    width: 42,
                    height: 42,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        AnimatedBuilder(
                          animation: spin,
                          builder: (context, _) {
                            return CustomPaint(
                              size: const Size.square(42),
                              painter: _RefreshRingPainter(
                                color: color,
                                track: theme.line,
                                progress: phase == _RefreshPhase.refreshing && !reduceMotion
                                    ? null
                                    : phase == _RefreshPhase.success || phase == _RefreshPhase.failure
                                        ? 1
                                        : progress,
                                turn: phase == _RefreshPhase.refreshing && !reduceMotion ? spin.value : 0,
                              ),
                            );
                          },
                        ),
                        _RefreshGlyph(phase: phase, color: color, spin: spin, reduceMotion: reduceMotion),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: phase == _RefreshPhase.failure ? theme.danger : theme.secondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RefreshGlyph extends StatelessWidget {
  const _RefreshGlyph({
    required this.phase,
    required this.color,
    required this.spin,
    required this.reduceMotion,
  });

  final _RefreshPhase phase;
  final Color color;
  final Animation<double> spin;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    if (phase == _RefreshPhase.success) {
      return Icon(Icons.check_rounded, size: 18, color: color);
    }
    if (phase == _RefreshPhase.failure) {
      return Icon(Icons.close_rounded, size: 18, color: color);
    }
    final logo = ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.asset(
        'assets/icons/sizes/icon-72.png',
        width: 22,
        height: 22,
        filterQuality: FilterQuality.medium,
      ),
    );
    if (phase == _RefreshPhase.refreshing && !reduceMotion) {
      return RotationTransition(turns: spin, child: logo);
    }
    return logo;
  }
}

class _RefreshRingPainter extends CustomPainter {
  const _RefreshRingPainter({
    required this.color,
    required this.track,
    required this.progress,
    required this.turn,
  });

  final Color color;
  final Color track;
  final double? progress;
  final double turn;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2 - 1.6;
    final trackPaint = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, radius, trackPaint);

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    final rect = Rect.fromCircle(center: center, radius: radius);
    if (progress == null) {
      canvas.drawArc(rect, turn * math.pi * 2, math.pi * 1.15, false, paint);
      return;
    }
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * progress!, false, paint);
  }

  @override
  bool shouldRepaint(covariant _RefreshRingPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.progress != progress ||
      oldDelegate.turn != turn ||
      oldDelegate.track != track;
}

class _NoGlowScrollBehavior extends ScrollBehavior {
  const _NoGlowScrollBehavior();

  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) {
    return child;
  }
}
