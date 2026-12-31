/// 悬浮 Tab 栏的位置，以及被它盖住的页面该如何留白。
///
/// 首页、分析、资产、我的的内容都从 Tab 栏下面穿过。和 Tab 栏有关联的底部
/// 内容统一从这里取值，不要再在页面里写死「安全区 + 108」这类数字。
class FloatingTabBarLayout {
  FloatingTabBarLayout._();

  /// Tab 栏本体高度。
  static const double height = 64;

  /// 无底部安全区时，Tab 栏距屏幕底部的距离。
  static const double float = 6;

  /// Tab 栏压进底部安全区的深度。
  ///
  /// 安全区比它还矮时，Tab 栏仍按 [float] 贴底悬浮。
  static const double overlap = 12;

  /// 列表底部留白：Tab 栏上方再留的呼吸空间。
  static const double contentGap = 16;

  /// 快捷记账菜单、选择栏等浮层与 Tab 栏之间的距离。
  static const double floatingGap = 12;

  /// Tab 栏距屏幕底部的距离。
  static double bottomInset(double safeBottom) {
    if (safeBottom <= 0) return float;
    return (safeBottom - overlap).clamp(float, double.infinity);
  }

  /// Tab 栏上沿距屏幕底部的距离。
  static double topInset(double safeBottom) => bottomInset(safeBottom) + height;

  /// 贴在 Tab 栏上方的浮层距屏幕底部的距离。
  static double aboveInset(double safeBottom) =>
      topInset(safeBottom) + floatingGap;

  /// 被 Tab 栏盖住的滚动内容需要的底部留白。
  static double contentInset(double safeBottom) =>
      topInset(safeBottom) + contentGap;
}
