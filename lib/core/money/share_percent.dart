/// [fen] 占 [totalFen] 的百分比，保留一位小数。
///
/// 合计不大于 0 时是 0.0%；有金额但不到 0.05% 时写成「<0.1%」。
String sharePercent(int fen, int totalFen) {
  if (totalFen <= 0) return '0.0%';
  final percent = (fen * 100 / totalFen).clamp(0.0, 100.0);
  if (fen > 0 && percent < 0.05) return '<0.1%';
  return '${percent.toStringAsFixed(1)}%';
}
