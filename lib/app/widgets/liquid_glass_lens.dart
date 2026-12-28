import 'dart:ui' as ui;

import 'package:flutter/material.dart';

class LiquidGlassLensShader {
  static ui.FragmentProgram? program;
  static Future<void>? _loading;

  static Future<void> ensureLoaded() {
    return _loading ??= () async {
      try {
        program = await ui.FragmentProgram.fromAsset('shaders/liquid_glass_lens.frag');
      } catch (_) {
        program = null;
      }
    }();
  }
}

class LiquidGlassLens extends StatefulWidget {
  const LiquidGlassLens({
    super.key,
    required this.stretchX,
    required this.stretchY,
    this.enableShader = true,
    this.borderRadius = 12,
  });

  final double stretchX;
  final double stretchY;
  final bool enableShader;
  final double borderRadius;

  @override
  State<LiquidGlassLens> createState() => _LiquidGlassLensState();
}

class _LiquidGlassLensState extends State<LiquidGlassLens> {
  ui.FragmentShader? _shader;

  @override
  void initState() {
    super.initState();
    LiquidGlassLensShader.ensureLoaded().then((_) {
      if (!mounted) return;
      final program = LiquidGlassLensShader.program;
      if (program != null) {
        _shader = program.fragmentShader();
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.circular(widget.borderRadius);
    final shape = RoundedSuperellipseBorder(borderRadius: radius);
    final shaderReady = widget.enableShader && _shader != null && ui.ImageFilter.isShaderFilterSupported;

    final Widget glass;
    if (shaderReady) {
      final shader = _shader!;
      shader.setFloat(2, 1.24);
      shader.setFloat(3, 0.07);
      shader.setFloat(4, dark ? 1.0 : 0.0);
      glass = BackdropFilter(
        filter: ui.ImageFilter.shader(shader),
        child: const _LensPaintSeed(),
      );
    } else {
      glass = BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: const SizedBox.expand(),
      );
    }

    return Transform(
      alignment: Alignment.center,
      transform: Matrix4.diagonal3Values(widget.stretchX, widget.stretchY, 1),
      filterQuality: FilterQuality.medium,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          shape: shape,
          shadows: [
            BoxShadow(
              color: dark ? const Color(0x3D6B93FF) : const Color(0x332F6BFF),
              blurRadius: 14,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: CustomPaint(
          foregroundPainter: _LiquidGlassRimPainter(
            dark: dark,
            borderRadius: widget.borderRadius,
          ),
          child: ClipRSuperellipse(
            borderRadius: radius,
            child: Stack(
              fit: StackFit.expand,
              children: [
                glass,
                DecoratedBox(
                  decoration: ShapeDecoration(
                    shape: RoundedSuperellipseBorder(
                      borderRadius: radius,
                      side: BorderSide(
                        color: dark ? const Color(0xCCFFFFFF) : const Color(0xFFFFFFFF),
                        width: 1.2,
                      ),
                    ),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: dark
                          ? const [Color(0xE6FFFFFF), Color(0xCCFFFFFF), Color(0xB3FFFFFF)]
                          : const [Color(0xF7FFFFFF), Color(0xF2FFFFFF), Color(0xEBFFFFFF)],
                    ),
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

class _LensPaintSeed extends StatelessWidget {
  const _LensPaintSeed();

  @override
  Widget build(BuildContext context) {
    return const CustomPaint(
      painter: _LensPaintSeedPainter(),
      child: SizedBox.expand(),
    );
  }
}

class _LensPaintSeedPainter extends CustomPainter {
  const _LensPaintSeedPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0x01FFFFFF);
    canvas.drawPoints(
      ui.PointMode.points,
      <Offset>[
        Offset.zero,
        Offset(size.width - 1, 0),
        Offset(0, size.height - 1),
        Offset(size.width - 1, size.height - 1),
      ],
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _LiquidGlassRimPainter extends CustomPainter {
  const _LiquidGlassRimPainter({
    required this.dark,
    required this.borderRadius,
  });

  final bool dark;
  final double borderRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = ui.RSuperellipse.fromRectAndRadius(
      Rect.fromLTWH(0.6, 0.6, size.width - 1.2, size.height - 1.2),
      Radius.circular(borderRadius),
    );
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..shader = SweepGradient(
        colors: dark
            ? const [
                Color(0x73FFFFFF),
                Color(0x1AFFFFFF),
                Color(0x0DFFFFFF),
                Color(0x3DFFFFFF),
                Color(0x73FFFFFF),
              ]
            : const [
                Color(0xFFFFFFFF),
                Color(0xB3FFFFFF),
                Color(0x73FFFFFF),
                Color(0xCCFFFFFF),
                Color(0xFFFFFFFF),
              ],
      ).createShader(rect);
    canvas.drawRSuperellipse(rrect, rim);

    final highlight = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color(dark ? 0x73FFFFFF : 0xB3FFFFFF),
          const Color(0x00FFFFFF),
        ],
      ).createShader(rect);
    canvas.drawRSuperellipse(rrect.deflate(1.2), highlight);
  }

  @override
  bool shouldRepaint(covariant _LiquidGlassRimPainter oldDelegate) =>
      oldDelegate.dark != dark || oldDelegate.borderRadius != borderRadius;
}
