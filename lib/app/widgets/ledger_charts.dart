import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/money/privacy_money.dart';
import '../theme/app_theme.dart';

/// 折线图上的一个点。
class ChartPoint {
  const ChartPoint({
    required this.axisLabel,
    required this.detailLabel,
    required this.value,
    this.count = 0,
  });

  /// 横轴上写的字。
  final String axisLabel;

  /// 点选后说明里写的字。
  final String detailLabel;

  /// 金额（分）。
  final int value;

  /// 笔数；不显示笔数的地方是 0。
  final int count;
}

/// 一天一个点的折线图，横轴上写哪些天：1 号、最后一天和每 5 天。
List<String> dayAxisLabels(int dayCount) {
  final labels = <String>{'1', '$dayCount'};
  for (final day in const [5, 10, 15, 20, 25]) {
    if (day < dayCount) labels.add('$day');
  }
  return labels.toList();
}

/// 可以点选的折线图：点一下或左右拖动，选中离手指最近的一个点。
class TrendChart extends StatelessWidget {
  const TrendChart({
    super.key,
    required this.points,
    required this.selectedIndex,
    required this.color,
    required this.axisLabels,
    required this.hideAmounts,
    required this.onSelect,
  });

  final List<ChartPoint> points;
  final int selectedIndex;
  final Color color;

  /// 要在横轴上写出来的 [ChartPoint.axisLabel]。
  final List<String> axisLabels;

  /// 隐私模式：图上的金额打码。
  final bool hideAmounts;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (details) =>
              onSelect(_indexFor(details.localPosition, size)),
          onHorizontalDragUpdate: (details) =>
              onSelect(_indexFor(details.localPosition, size)),
          child: CustomPaint(
            painter: TrendLinePainter(
              points: points,
              selectedIndex: selectedIndex,
              color: color,
              axisLabels: axisLabels,
              hideAmounts: hideAmounts,
            ),
            child: const SizedBox.expand(),
          ),
        );
      },
    );
  }

  int _indexFor(Offset local, Size size) {
    if (points.isEmpty) return 0;
    final plot = TrendLinePainter.plotRect(size);
    if (points.length == 1) return 0;
    final t = ((local.dx - plot.left) / plot.width).clamp(0.0, 1.0);
    return (t * (points.length - 1)).round();
  }
}

/// 折线图画法：淡色填充、折线和数据点，选中的点放大并在上面标出金额。
class TrendLinePainter extends CustomPainter {
  const TrendLinePainter({
    required this.points,
    required this.selectedIndex,
    required this.color,
    required this.axisLabels,
    required this.hideAmounts,
  });

  final List<ChartPoint> points;
  final int selectedIndex;
  final Color color;
  final List<String> axisLabels;
  final bool hideAmounts;

  static const _left = 42.0;
  static const _right = 8.0;
  static const _top = 22.0;
  static const _bottom = 24.0;

  /// 画数据的区域：左边留出写纵轴金额的位置，下面留出写日期的位置。
  static Rect plotRect(Size size) {
    return Rect.fromLTRB(
      _left,
      _top,
      size.width - _right,
      size.height - _bottom,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    final plot = plotRect(size);
    final values = points.map((point) => point.value).toList();
    final maxValue = niceAxisMax(
      values.fold<int>(0, (max, value) => value > max ? value : max),
    );
    final grid = Paint()
      ..color = AppTheme.line
      ..strokeWidth = 1;
    final labelStyle = const TextStyle(
      fontSize: 10,
      color: AppTheme.muted,
      fontFeatures: [FontFeature.tabularFigures()],
    );

    for (final tick in [0.0, 0.5, 1.0]) {
      final y = plot.bottom - plot.height * tick;
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), grid);
      final text = TextPainter(
        text: TextSpan(
          text: privacyFen((maxValue * tick).round(), hidden: hideAmounts),
          style: labelStyle,
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: _left - 6);
      text.paint(canvas, Offset(_left - 6 - text.width, y - text.height / 2));
    }

    Offset pointAt(int index) {
      final x = points.length == 1
          ? plot.center.dx
          : plot.left + plot.width * index / (points.length - 1);
      final y = plot.bottom - (values[index] / maxValue) * plot.height;
      return Offset(x, y);
    }

    final fill = Path();
    final line = Path();
    for (var i = 0; i < values.length; i++) {
      final offset = pointAt(i);
      if (i == 0) {
        line.moveTo(offset.dx, offset.dy);
        fill.moveTo(offset.dx, plot.bottom);
        fill.lineTo(offset.dx, offset.dy);
      } else {
        line.lineTo(offset.dx, offset.dy);
        fill.lineTo(offset.dx, offset.dy);
      }
    }
    fill.lineTo(pointAt(values.length - 1).dx, plot.bottom);
    fill.close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: 0.22),
            color.withValues(alpha: 0.02),
          ],
        ).createShader(plot),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..strokeWidth = 2.6
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    for (var i = 0; i < values.length; i++) {
      final offset = pointAt(i);
      final selected = i == selectedIndex;
      if (values[i] > 0 || selected) {
        canvas.drawCircle(offset, selected ? 5.2 : 3.2, Paint()..color = color);
        if (selected) {
          canvas.drawCircle(
            offset,
            8.5,
            Paint()
              ..color = color.withValues(alpha: 0.18)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3,
          );
        }
      }
    }

    if (selectedIndex >= 0 && selectedIndex < points.length) {
      final selected = pointAt(selectedIndex);
      canvas.drawLine(
        Offset(selected.dx, plot.top),
        Offset(selected.dx, plot.bottom),
        Paint()
          ..color = color.withValues(alpha: 0.28)
          ..strokeWidth = 1,
      );
      final valueText = TextPainter(
        text: TextSpan(
          text: privacyFen(values[selectedIndex], hidden: hideAmounts),
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final dx = (selected.dx - valueText.width / 2).clamp(
        plot.left,
        plot.right - valueText.width,
      );
      valueText.paint(canvas, Offset(dx, 2));
    }

    final visible = axisLabels.toSet();
    for (var i = 0; i < points.length; i++) {
      if (!visible.contains(points[i].axisLabel)) continue;
      final text = TextPainter(
        text: TextSpan(text: points[i].axisLabel, style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      final x = pointAt(i).dx;
      final dx = (x - text.width / 2).clamp(0.0, size.width - text.width);
      text.paint(canvas, Offset(dx, plot.bottom + 6));
    }
  }

  @override
  bool shouldRepaint(covariant TrendLinePainter oldDelegate) =>
      oldDelegate.points != points ||
      oldDelegate.selectedIndex != selectedIndex ||
      oldDelegate.color != color ||
      oldDelegate.axisLabels != axisLabels ||
      oldDelegate.hideAmounts != hideAmounts;
}

/// 纵轴最上面一格的金额（分）：取 1、2、5、10 乘 10 的整数次方，刻度是整数。
///
/// 只用来定刻度，不参与任何合计；没有金额时按 100.00 画。
int niceAxisMax(int maxFen) {
  if (maxFen <= 0) return 10000;
  final yuan = maxFen / 100;
  final magnitude = _magnitude(yuan);
  final normalized = yuan / magnitude;
  final nice = normalized <= 1
      ? 1
      : normalized <= 2
      ? 2
      : normalized <= 5
      ? 5
      : 10;
  return (nice * magnitude * 100).round();
}

double _magnitude(double value) {
  var magnitude = 1.0;
  var current = value;
  while (current >= 10) {
    current /= 10;
    magnitude *= 10;
  }
  while (current < 1 && current > 0) {
    current *= 10;
    magnitude /= 10;
  }
  return magnitude;
}

/// 扇形图的一段。
class ShareSlice {
  const ShareSlice({required this.color, required this.fen});

  final Color color;

  /// 这一段的金额（分），决定它占多大。
  final int fen;
}

/// 可以点选的环形扇形图，中间显示标题、数值和一行说明。
class CategoryShareChart extends StatelessWidget {
  const CategoryShareChart({
    super.key,
    required this.slices,
    required this.selectedIndex,
    required this.onSelect,
    required this.centerTitle,
    required this.centerValue,
    required this.centerHint,
    this.detectorKey,
  });

  final List<ShareSlice> slices;

  /// 选中的段在 [slices] 里的位置；没有选中的段时是 null。
  final int? selectedIndex;
  final ValueChanged<int> onSelect;
  final String centerTitle;
  final String centerValue;
  final String centerHint;

  /// 加在接收点击的那一层上，测试按它找位置。
  final Key? detectorKey;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        return SizedBox.expand(
          child: GestureDetector(
            key: detectorKey,
            behavior: HitTestBehavior.opaque,
            onTapDown: (details) {
              final index = ShareChartPainter.indexFor(
                details.localPosition,
                size,
                slices,
              );
              if (index != null) onSelect(index);
            },
            child: Semantics(
              label: '分类占比扇形图',
              child: CustomPaint(
                painter: ShareChartPainter(
                  slices: slices,
                  selectedIndex: selectedIndex,
                ),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        centerTitle,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.secondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        centerValue,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.ink,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        centerHint,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppTheme.muted,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 环形扇形图的画法：选中的一段加粗、往外扩一点。第一段从正上方开始，顺时针排。
class ShareChartPainter extends CustomPainter {
  const ShareChartPainter({required this.slices, required this.selectedIndex});

  final List<ShareSlice> slices;
  final int? selectedIndex;

  static const _stroke = 22.0;
  static const _selectedStroke = 26.0;
  static const _gap = 0.035;

  /// 圆环中心线围成的正方形，外扩 [inflate]。
  static Rect ringRect(Size size, {double inflate = 0}) {
    final side = math.max(
      0.0,
      math.min(size.width, size.height) - _selectedStroke - 20 + inflate,
    );
    return Rect.fromCenter(
      center: size.center(Offset.zero),
      width: side,
      height: side,
    );
  }

  /// 落在 [local] 的是哪一段；点在圆环外面时是 null。
  static int? indexFor(Offset local, Size size, List<ShareSlice> slices) {
    if (slices.isEmpty) return null;
    final rect = ringRect(size);
    final center = rect.center;
    final radius = rect.width / 2;
    final distance = (local - center).distance;
    final inner = radius - _selectedStroke / 2 - 8;
    final outer = radius + _selectedStroke / 2 + 8;
    if (distance < inner || distance > outer) return null;

    final total = slices.fold<int>(0, (sum, slice) => sum + slice.fen);
    if (total <= 0) return null;

    var angle =
        math.atan2(local.dy - center.dy, local.dx - center.dx) + math.pi / 2;
    if (angle < 0) angle += math.pi * 2;

    var start = 0.0;
    for (var i = 0; i < slices.length; i++) {
      final sweep = math.pi * 2 * slices[i].fen / total;
      if (angle >= start && angle < start + sweep) return i;
      start += sweep;
    }
    return slices.length - 1;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (slices.isEmpty) return;
    final total = slices.fold<int>(0, (sum, slice) => sum + slice.fen);
    if (total <= 0) return;

    if (slices.length == 1) {
      final selected = selectedIndex == 0;
      final rect = ringRect(size, inflate: selected ? 6 : 0);
      canvas.drawArc(
        rect,
        0,
        math.pi * 2,
        false,
        Paint()
          ..color = slices.first.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = selected ? _selectedStroke : _stroke
          ..strokeCap = StrokeCap.butt,
      );
      return;
    }

    var start = -math.pi / 2;
    for (var i = 0; i < slices.length; i++) {
      final sweep = math.pi * 2 * slices[i].fen / total;
      final selected = i == selectedIndex;
      final gap = sweep > _gap * 2.4 ? _gap : 0.0;
      final rect = ringRect(size, inflate: selected ? 6 : 0);
      canvas.drawArc(
        rect,
        start + gap / 2,
        math.max(sweep - gap, 0.01),
        false,
        Paint()
          ..color = slices[i].color
          ..style = PaintingStyle.stroke
          ..strokeWidth = selected ? _selectedStroke : _stroke
          ..strokeCap = StrokeCap.butt,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant ShareChartPainter oldDelegate) =>
      oldDelegate.slices != slices ||
      oldDelegate.selectedIndex != selectedIndex;
}

/// 柱形图上的一根柱。
class ChartBar {
  const ChartBar({required this.label, required this.value});

  /// 横轴上写的字。
  final String label;

  /// 金额（分）。
  final int value;
}

/// 可以点选的柱形图：[highlightIndex] 那一根是主角，用实色，其余用浅色。
/// 点一下或左右拖动，选中离手指最近的一根，在它顶上标出金额。
class BarChart extends StatelessWidget {
  const BarChart({
    super.key,
    required this.bars,
    required this.highlightIndex,
    required this.selectedIndex,
    required this.color,
    required this.hideAmounts,
    required this.onSelect,
  });

  final List<ChartBar> bars;
  final int highlightIndex;
  final int selectedIndex;

  /// 单一系列只用一种颜色，深浅表示是不是主角。
  final Color color;

  /// 隐私模式：图上的金额打码。
  final bool hideAmounts;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        int indexFor(Offset local) =>
            BarChartPainter.indexFor(local, size, bars.length);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (details) => onSelect(indexFor(details.localPosition)),
          onHorizontalDragUpdate: (details) =>
              onSelect(indexFor(details.localPosition)),
          child: Semantics(
            // 柱子是画出来的，读屏读不到：把每一根的月份和金额都念出来。
            label: [
              for (final bar in bars)
                '${bar.label} ${privacyFen(bar.value, hidden: hideAmounts)}',
            ].join('，'),
            excludeSemantics: true,
            child: CustomPaint(
              painter: BarChartPainter(
                bars: bars,
                highlightIndex: highlightIndex,
                selectedIndex: selectedIndex,
                color: color,
                hideAmounts: hideAmounts,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        );
      },
    );
  }
}

/// 柱形图画法：细柱、顶上两个圆角、底下贴着基线；只有选中那根的顶上写金额。
class BarChartPainter extends CustomPainter {
  const BarChartPainter({
    required this.bars,
    required this.highlightIndex,
    required this.selectedIndex,
    required this.color,
    required this.hideAmounts,
  });

  final List<ChartBar> bars;
  final int highlightIndex;
  final int selectedIndex;
  final Color color;
  final bool hideAmounts;

  static const _left = 42.0;
  static const _right = 8.0;
  static const _top = 22.0;
  static const _bottom = 24.0;
  static const _barWidth = 24.0;

  /// 画柱子的区域：左边留出写纵轴金额的位置，上面留出写选中金额的位置。
  static Rect plotRect(Size size) {
    return Rect.fromLTRB(
      _left,
      _top,
      size.width - _right,
      size.height - _bottom,
    );
  }

  /// 第 [index] 根柱的中心：每根柱在自己的格子里居中。
  static Offset barCenter(int index, int count, Size size) {
    final plot = plotRect(size);
    return Offset(
      plot.left + plot.width * (index + 0.5) / count,
      plot.center.dy,
    );
  }

  /// 落在 [local] 的是哪一根。按格子算而不是按柱子本身，格子有多宽就能点多宽。
  static int indexFor(Offset local, Size size, int count) {
    if (count <= 0) return 0;
    final plot = plotRect(size);
    return ((local.dx - plot.left) * count / plot.width).floor().clamp(
      0,
      count - 1,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (bars.isEmpty) return;
    final plot = plotRect(size);
    final maxValue = niceAxisMax(
      bars.fold<int>(0, (max, bar) => bar.value > max ? bar.value : max),
    );
    final grid = Paint()
      ..color = AppTheme.line
      ..strokeWidth = 1;
    final labelStyle = const TextStyle(
      fontSize: 10,
      color: AppTheme.muted,
      fontFeatures: [FontFeature.tabularFigures()],
    );
    const ticks = [0.0, 0.5, 1.0];
    final tickLabels = _tickLabels(
      [for (final tick in ticks) (maxValue * tick).round()],
      labelStyle,
      _left - 6,
    );

    for (var i = 0; i < ticks.length; i++) {
      final y = plot.bottom - plot.height * ticks[i];
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), grid);
      final text = TextPainter(
        text: TextSpan(text: tickLabels[i], style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, Offset(_left - 6 - text.width, y - text.height / 2));
    }

    // 柱子不占满格子，剩下的留白把相邻的柱子分开。
    final barWidth = math.min(_barWidth, (plot.width / bars.length) * 0.6);
    var selectedTop = plot.bottom;
    for (var i = 0; i < bars.length; i++) {
      final center = barCenter(i, bars.length, size).dx;
      // 没有金额的月份不画柱，只留月份。
      final height = bars[i].value <= 0
          ? 0.0
          : plot.height * bars[i].value / maxValue;
      if (height > 0) {
        final radius = Radius.circular(math.min(4.0, height));
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTRB(
              center - barWidth / 2,
              plot.bottom - height,
              center + barWidth / 2,
              plot.bottom,
            ),
            topLeft: radius,
            topRight: radius,
          ),
          Paint()
            ..color = i == highlightIndex
                ? color
                : color.withValues(alpha: 0.2),
        );
      }
      if (i == selectedIndex) selectedTop = plot.bottom - height;

      final selected = i == selectedIndex;
      final text = TextPainter(
        text: TextSpan(
          text: bars[i].label,
          style: selected
              ? labelStyle.copyWith(
                  color: AppTheme.ink,
                  fontWeight: FontWeight.w700,
                )
              : labelStyle,
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final dx = (center - text.width / 2).clamp(0.0, size.width - text.width);
      text.paint(canvas, Offset(dx, plot.bottom + 6));
    }

    // 数值只标在选中的那根上，其余的点一下就能看。
    final value = TextPainter(
      text: TextSpan(
        text: privacyFen(bars[selectedIndex].value, hidden: hideAmounts),
        style: labelStyle.copyWith(
          color: AppTheme.ink,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final center = barCenter(selectedIndex, bars.length, size).dx;
    final dx = (center - value.width / 2).clamp(
      plot.left,
      math.max<double>(plot.left, plot.right - value.width),
    );
    value.paint(canvas, Offset(dx, selectedTop - value.height - 4));
  }

  /// 纵轴三个刻度各写什么。整条轴用同一种写法：先照常写「2500.00」，
  /// 最宽的那个写不下时去掉小数（「2500」），再写不下用「万」（「2.5万」）。
  List<String> _tickLabels(List<int> ticks, TextStyle style, double maxWidth) {
    List<String> write(int plainness) => [
      for (final tick in ticks) _tickText(tick, plainness),
    ];
    var labels = write(0);
    for (
      var plainness = 1;
      plainness <= 2 && !_fit(labels, style, maxWidth);
      plainness += 1
    ) {
      labels = write(plainness);
    }
    return labels;
  }

  String _tickText(int fen, int plainness) {
    if (hideAmounts) return privacyFen(fen, hidden: true);
    final text = privacyFen(fen, hidden: false);
    if (plainness == 0 || fen % 100 != 0) return text;
    final yuan = fen ~/ 100;
    if (plainness == 1) return '$yuan';
    // 满 1 万才用「万」，最多两位小数，末尾的 0 不写。
    if (fen < 1000000) return '$yuan';
    final hundredths = fen ~/ 10000;
    final whole = hundredths ~/ 100;
    final fraction = hundredths % 100;
    final digits = fraction == 0
        ? ''
        : fraction % 10 == 0
        ? '.${fraction ~/ 10}'
        : '.$fraction';
    return '$whole$digits万';
  }

  bool _fit(List<String> labels, TextStyle style, double maxWidth) {
    for (final label in labels) {
      final text = TextPainter(
        text: TextSpan(text: label, style: style),
        textDirection: TextDirection.ltr,
      )..layout();
      if (text.width > maxWidth) return false;
    }
    return true;
  }

  @override
  bool shouldRepaint(covariant BarChartPainter oldDelegate) =>
      oldDelegate.bars != bars ||
      oldDelegate.highlightIndex != highlightIndex ||
      oldDelegate.selectedIndex != selectedIndex ||
      oldDelegate.color != color ||
      oldDelegate.hideAmounts != hideAmounts;
}
