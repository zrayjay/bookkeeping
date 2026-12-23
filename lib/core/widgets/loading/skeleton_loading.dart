import 'package:flutter/material.dart';

import 'loading_theme.dart';

class SkeletonScope extends StatefulWidget {
  const SkeletonScope({super.key, required this.child});

  final Widget child;

  static Animation<double>? of(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<_SkeletonTicker>()?.animation;
  }

  @override
  State<SkeletonScope> createState() => _SkeletonScopeState();
}

class _SkeletonScopeState extends State<SkeletonScope> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: LoadingTheme.shimmer)..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _SkeletonTicker(animation: _controller, child: widget.child);
  }
}

class _SkeletonTicker extends InheritedWidget {
  const _SkeletonTicker({required this.animation, required super.child});

  final Animation<double> animation;

  @override
  bool updateShouldNotify(covariant _SkeletonTicker oldWidget) => animation != oldWidget.animation;
}

class SkeletonBone extends StatelessWidget {
  const SkeletonBone({
    super.key,
    this.width,
    this.height = 12,
    this.radius = 8,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final theme = LoadingTheme.of(context);
    final animation = SkeletonScope.of(context);
    final bone = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: theme.bone,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
    if (animation == null) {
      return bone;
    }
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) {
            final slide = animation.value * 2 - 0.5;
            return LinearGradient(
              begin: Alignment(-1 + slide, 0),
              end: Alignment(slide, 0),
              colors: [theme.bone, theme.highlight, theme.bone],
              stops: const [0.25, 0.5, 0.75],
            ).createShader(bounds);
          },
          child: child,
        );
      },
      child: bone,
    );
  }
}

class SkeletonLoading extends StatelessWidget {
  const SkeletonLoading({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SkeletonScope(child: child);
  }
}

class SkeletonList extends StatelessWidget {
  const SkeletonList({
    super.key,
    this.itemCount = 4,
    this.padding = const EdgeInsets.fromLTRB(20, 8, 20, 24),
  });

  final int itemCount;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final theme = LoadingTheme.of(context);
    final list = Padding(
      padding: padding,
      child: Column(
        children: [
          for (var i = 0; i < itemCount; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
              decoration: BoxDecoration(
                color: theme.surface,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Row(
                children: [
                  SkeletonBone(width: 42, height: 42, radius: 14),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SkeletonBone(width: 120, height: 14),
                        SizedBox(height: 8),
                        SkeletonBone(width: 72, height: 10),
                      ],
                    ),
                  ),
                  SkeletonBone(width: 56, height: 14),
                ],
              ),
            ),
          ],
        ],
      ),
    );
    return SkeletonLoading(
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxHeight.isFinite) {
            return SingleChildScrollView(child: list);
          }
          return list;
        },
      ),
    );
  }
}
