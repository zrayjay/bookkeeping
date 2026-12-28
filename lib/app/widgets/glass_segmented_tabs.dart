import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../theme/app_theme.dart';
import 'liquid_glass_lens.dart';

class GlassSegmentedTabs extends StatefulWidget {
  const GlassSegmentedTabs({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onSelect,
    this.height = 42,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final double height;

  @override
  State<GlassSegmentedTabs> createState() => _GlassSegmentedTabsState();
}

class _GlassSegmentedTabsState extends State<GlassSegmentedTabs>
    with SingleTickerProviderStateMixin {
  static final _spring = SpringDescription.withDurationAndBounce(
    duration: const Duration(milliseconds: 420),
    bounce: 0.18,
  );

  late final AnimationController _lensController;
  double _fromSlot = 0;
  double _toSlot = 0;

  double get _slot {
    final t = _lensController.value.clamp(0.0, 1.18);
    return _fromSlot + (_toSlot - _fromSlot) * t;
  }

  @override
  void initState() {
    super.initState();
    _fromSlot = widget.selectedIndex.toDouble();
    _toSlot = _fromSlot;
    _lensController = AnimationController.unbounded(vsync: this, value: 1);
  }

  @override
  void didUpdateWidget(covariant GlassSegmentedTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.selectedIndex.toDouble();
    if (next == _toSlot) return;
    _fromSlot = _slot;
    _toSlot = next;
    if (MediaQuery.disableAnimationsOf(context)) {
      _lensController.value = 1;
      return;
    }
    _lensController.animateWith(
      SpringSimulation(_spring, 0, 1, _lensController.velocity),
    );
  }

  @override
  void dispose() {
    _lensController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const trackRadius = 14.0;
    const lensInset = 4.0;
    const lensRadius = trackRadius - lensInset;
    final radius = BorderRadius.circular(trackRadius);
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: RoundedSuperellipseBorder(borderRadius: radius),
        shadows: const [
          BoxShadow(
            color: Color(0x14101828),
            blurRadius: 20,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: ClipRSuperellipse(
        borderRadius: radius,
        child: SizedBox(
          height: widget.height,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final slotWidth = constraints.maxWidth / widget.labels.length;
              final lensWidth = slotWidth - lensInset * 2;
              final lensHeight = widget.height - lensInset * 2;
              return AnimatedBuilder(
                animation: _lensController,
                builder: (context, _) {
                  final travel = (_toSlot - _fromSlot).abs();
                  final speed = _lensController.velocity.abs();
                  final stretch =
                      (speed * 0.045 * travel.clamp(0.0, 2.0)).clamp(0.0, 0.12);
                  final stretchX = 1 + stretch;
                  final stretchY = 1 - stretch * 0.55;
                  final centerX = (_slot + 0.5) * slotWidth;
                  return Stack(
                    children: [
                      Positioned.fill(
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                          child: DecoratedBox(
                            decoration: ShapeDecoration(
                              color: const Color(0x8CFFFFFF),
                              shape: RoundedSuperellipseBorder(
                                borderRadius: radius,
                                side: const BorderSide(
                                  color: Color(0xB3FFFFFF),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        key: const ValueKey('glass-segmented-lens'),
                        left: centerX - lensWidth / 2,
                        top: lensInset,
                        width: lensWidth,
                        height: lensHeight,
                        child: LiquidGlassLens(
                          stretchX: stretchX,
                          stretchY: stretchY,
                          enableShader: !_lensController.isAnimating,
                          borderRadius: lensRadius,
                        ),
                      ),
                      Row(
                        children: [
                          for (var i = 0; i < widget.labels.length; i++)
                            Expanded(
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => widget.onSelect(i),
                                child: Center(
                                  child: AnimatedDefaultTextStyle(
                                    duration: const Duration(milliseconds: 240),
                                    curve: Curves.easeOutCubic,
                                    style: TextStyle(
                                      fontSize: 14,
                                      height: 1,
                                      color: widget.selectedIndex == i
                                          ? AppTheme.primary
                                          : const Color(0xFF8B93A1),
                                      fontWeight: widget.selectedIndex == i
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                    ),
                                    child: Text(widget.labels[i]),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}
