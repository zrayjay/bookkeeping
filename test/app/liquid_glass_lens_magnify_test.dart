import 'package:bookkeeping/app/widgets/liquid_glass_lens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('liquid glass lens loads shader and paints over striped backdrop', (tester) async {
    await LiquidGlassLensShader.ensureLoaded();
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              Positioned.fill(child: CustomPaint(painter: _StripePainter())),
              Center(
                child: SizedBox(
                  width: 120,
                  height: 120,
                  child: LiquidGlassLens(stretchX: 1, stretchY: 1),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byType(LiquidGlassLens), findsOneWidget);
    expect(LiquidGlassLensShader.program, isNotNull);
  });
}

class _StripePainter extends CustomPainter {
  const _StripePainter();

  @override
  void paint(Canvas canvas, Size size) {
    const stripe = 10.0;
    for (var x = 0.0; x < size.width; x += stripe) {
      final paint = Paint()..color = ((x / stripe).floor().isEven) ? const Color(0xFF1D4ED8) : const Color(0xFFF8FAFC);
      canvas.drawRect(Rect.fromLTWH(x, 0, stripe, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
