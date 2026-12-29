import 'package:flutter/material.dart';

bool isAccountBrandIcon(String key) => key == 'wechat' || key == 'alipay';

class AccountBrandMark extends StatelessWidget {
  const AccountBrandMark({
    super.key,
    required this.brand,
    this.size = 24,
    this.color,
  });

  final String brand;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final wechat = brand == 'wechat';
    final resolved = color ?? IconTheme.of(context).color ?? const Color(0xFF475467);
    return Semantics(
      label: wechat ? '微信' : '支付宝',
      child: SizedBox(
        key: ValueKey('account-brand-$brand'),
        width: size,
        height: size,
        child: wechat
            ? CustomPaint(painter: _WeChatMarkPainter(resolved))
            : Center(
                child: Text(
                  '支',
                  style: TextStyle(
                    color: resolved,
                    fontSize: size * 0.86,
                    fontWeight: FontWeight.w800,
                    height: 1,
                  ),
                ),
              ),
      ),
    );
  }
}

class _WeChatMarkPainter extends CustomPainter {
  const _WeChatMarkPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    canvas.saveLayer(Offset.zero & size, Paint());

    final back = Path()
      ..addOval(Rect.fromCenter(center: Offset(w * 0.66, h * 0.36), width: w * 0.56, height: h * 0.46));
    final backTail = Path()
      ..moveTo(w * 0.82, h * 0.50)
      ..lineTo(w * 0.98, h * 0.62)
      ..lineTo(w * 0.74, h * 0.54)
      ..close();
    canvas.drawPath(back, paint);
    canvas.drawPath(backTail, paint);

    final front = Path()
      ..addOval(Rect.fromCenter(center: Offset(w * 0.36, h * 0.56), width: w * 0.64, height: h * 0.52));
    final frontTail = Path()
      ..moveTo(w * 0.20, h * 0.72)
      ..lineTo(w * 0.06, h * 0.92)
      ..lineTo(w * 0.36, h * 0.76)
      ..close();
    canvas.drawPath(front, paint);
    canvas.drawPath(frontTail, paint);

    final cut = Paint()..blendMode = BlendMode.clear;
    canvas.drawCircle(Offset(w * 0.26, h * 0.54), w * 0.07, cut);
    canvas.drawCircle(Offset(w * 0.46, h * 0.54), w * 0.07, cut);
    canvas.drawCircle(Offset(w * 0.56, h * 0.34), w * 0.055, cut);
    canvas.drawCircle(Offset(w * 0.74, h * 0.34), w * 0.055, cut);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _WeChatMarkPainter oldDelegate) => oldDelegate.color != color;
}
