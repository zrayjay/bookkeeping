import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/widgets/loading/inline_loading.dart';
import '../theme/app_overlay_colors.dart';

class AppOverlay {
  static const barrier = Color(0x59000000);
  static const sheetRadius = 24.0;
  static const dialogRadius = 20.0;
  static const buttonHeight = 48.0;
  static const pageInset = 20.0;
  static const animation = AnimationStyle(
    duration: Duration(milliseconds: 260),
    reverseDuration: Duration(milliseconds: 220),
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );
}

/// 底部弹层最多能占多高：没有键盘时最多占屏高 86%；键盘弹出后，以键盘
/// 上方的空间为上限。
double _sheetMaxHeight(BuildContext context) {
  final height = MediaQuery.sizeOf(context).height;
  return math.max(
    0.0,
    math.min(height * 0.86, height - MediaQuery.viewInsetsOf(context).bottom),
  );
}

Future<T?> showAppBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    backgroundColor: Colors.transparent,
    barrierColor: AppOverlay.barrier,
    elevation: 0,
    sheetAnimationStyle: AppOverlay.animation,
    builder: (context) {
      final colors = AppOverlayColors.of(context);
      return Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Material(
          color: colors.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppOverlay.sheetRadius),
          ),
          clipBehavior: Clip.antiAlias,
          child: builder(context),
        ),
      );
    },
  );
}

Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: AppOverlay.barrier,
    transitionDuration:
        AppOverlay.animation.duration ?? const Duration(milliseconds: 260),
    pageBuilder: (context, animation, secondaryAnimation) {
      return builder(context);
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.96, end: 1).animate(curved),
          child: child,
        ),
      );
    },
  );
}

Future<bool> showAppConfirmDialog({
  required BuildContext context,
  required String title,
  String? message,
  String cancelLabel = '取消',
  String confirmLabel = '确定',
  bool destructive = false,
  Future<void> Function()? onConfirm,
}) async {
  final result = await showAppDialog<bool>(
    context: context,
    barrierDismissible: onConfirm == null,
    builder: (context) => AppConfirmDialog(
      title: title,
      message: message,
      cancelLabel: cancelLabel,
      confirmLabel: confirmLabel,
      destructive: destructive,
      onConfirm: onConfirm,
    ),
  );
  return result == true;
}

Future<T?> showAppActionSheet<T>({
  required BuildContext context,
  required List<AppActionSheetItem<T>> items,
  String? title,
  String cancelLabel = '取消',
}) {
  return showAppBottomSheet<T>(
    context: context,
    builder: (context) =>
        AppActionSheet<T>(title: title, items: items, cancelLabel: cancelLabel),
  );
}

class AppSheetScaffold extends StatelessWidget {
  const AppSheetScaffold({
    super.key,
    required this.child,
    this.title,
    this.leading,
    this.trailing,
    this.footer,
    this.scrollable = false,
    this.fillBody = false,
  });

  final Widget child;
  final String? title;
  final Widget? leading;
  final Widget? trailing;
  final Widget? footer;
  final bool scrollable;

  /// 让 [child] 拿到「弹层里剩下的高度」这个上限，自己决定用多少。
  ///
  /// 默认不传时 [child] 的高度没有上限，放多少显示多少，超出了就溢出。
  /// 自己排布内部滚动区域、又不适合整体套一层滚动的弹层（周选择器的周
  /// 网格）打开它：横屏、分屏这类很矮的窗口里，[child] 里的弹性子项才有
  /// 空间可让。和 [scrollable] 不能同时用。
  final bool fillBody;

  @override
  Widget build(BuildContext context) {
    final colors = AppOverlayColors.of(context);
    final maxHeight = _sheetMaxHeight(context);
    final body = scrollable
        ? ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight * 0.62),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppOverlay.pageInset,
                8,
                AppOverlay.pageInset,
                8,
              ),
              child: child,
            ),
          )
        : Padding(
            padding: const EdgeInsets.fromLTRB(
              AppOverlay.pageInset,
              8,
              AppOverlay.pageInset,
              8,
            ),
            child: child,
          );

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: colors.handle,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            if (title != null || leading != null || trailing != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
                child: SizedBox(
                  height: 44,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 72,
                        child: leading ?? const SizedBox.shrink(),
                      ),
                      Expanded(
                        child: Text(
                          title ?? '',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w500,
                            color: colors.ink,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 72,
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: trailing ?? const SizedBox.shrink(),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              const SizedBox(height: 12),
            // fillBody：让 child 拿到「弹层里剩下的高度」这个上限（loose：
            // 可以比它矮，但不能超过）。它要直接挂在这一列的弹性位置上。
            if (fillBody) Flexible(fit: FlexFit.loose, child: body) else body,
            if (footer != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppOverlay.pageInset,
                  8,
                  AppOverlay.pageInset,
                  16,
                ),
                child: SizedBox(width: double.infinity, child: footer),
              )
            else
              const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}

class AppConfirmDialog extends StatefulWidget {
  const AppConfirmDialog({
    super.key,
    required this.title,
    this.message,
    this.cancelLabel = '取消',
    this.confirmLabel = '确定',
    this.destructive = false,
    this.onConfirm,
  });

  final String title;
  final String? message;
  final String cancelLabel;
  final String confirmLabel;
  final bool destructive;
  final Future<void> Function()? onConfirm;

  @override
  State<AppConfirmDialog> createState() => _AppConfirmDialogState();
}

class _AppConfirmDialogState extends State<AppConfirmDialog> {
  bool _loading = false;
  String? _error;

  Future<void> _confirm() async {
    if (_loading) return;
    final action = widget.onConfirm;
    if (action == null) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await action();
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppOverlayColors.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Material(
            color: colors.surface,
            borderRadius: BorderRadius.circular(AppOverlay.dialogRadius),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: colors.ink,
                    ),
                  ),
                  if (widget.message != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      widget.message!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.45,
                        color: colors.secondary,
                      ),
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: colors.danger),
                    ),
                  ],
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: AppOverlayButton(
                          label: widget.cancelLabel,
                          onPressed: _loading
                              ? null
                              : () => Navigator.pop(context, false),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: AppOverlayButton(
                          label: widget.confirmLabel,
                          filled: true,
                          destructive: widget.destructive,
                          loading: _loading,
                          onPressed: _confirm,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AppActionSheet<T> extends StatelessWidget {
  const AppActionSheet({
    super.key,
    required this.items,
    this.title,
    this.cancelLabel = '取消',
  });

  final List<AppActionSheetItem<T>> items;
  final String? title;
  final String cancelLabel;

  @override
  Widget build(BuildContext context) {
    final colors = AppOverlayColors.of(context);
    return AppSheetScaffold(
      title: title,
      scrollable: items.length > 7,
      footer: SizedBox(
        width: double.infinity,
        child: AppOverlayButton(
          label: cancelLabel,
          onPressed: () => Navigator.pop(context),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) Divider(height: 1, color: colors.line),
            _ActionSheetTile(item: items[i]),
          ],
        ],
      ),
    );
  }
}

class AppActionSheetItem<T> {
  const AppActionSheetItem({
    required this.value,
    required this.label,
    this.icon,
    this.leading,
    this.destructive = false,
    this.selected = false,
  });

  final T value;
  final String label;
  final IconData? icon;
  final Widget? leading;
  final bool destructive;
  final bool selected;
}

class _ActionSheetTile<T> extends StatelessWidget {
  const _ActionSheetTile({required this.item});

  final AppActionSheetItem<T> item;

  @override
  Widget build(BuildContext context) {
    final colors = AppOverlayColors.of(context);
    final color = item.destructive ? colors.danger : colors.ink;
    return InkWell(
      onTap: () => Navigator.pop(context, item.value),
      child: SizedBox(
        height: 52,
        child: Row(
          children: [
            if (item.leading != null) ...[
              item.leading!,
              const SizedBox(width: 12),
            ] else if (item.icon != null) ...[
              Icon(item.icon, size: 20, color: color),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Text(
                item.label,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  color: color,
                ),
              ),
            ),
            if (item.selected)
              Icon(Icons.check_rounded, size: 20, color: colors.primary),
          ],
        ),
      ),
    );
  }
}

class AppOverlayButton extends StatelessWidget {
  const AppOverlayButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.filled = false,
    this.destructive = false,
    this.loading = false,
    this.compact = false,
    this.backgroundColor,
    this.foregroundColor,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool filled;
  final bool destructive;
  final bool loading;
  final bool compact;
  final Color? backgroundColor;
  final Color? foregroundColor;

  @override
  Widget build(BuildContext context) {
    final colors = AppOverlayColors.of(context);
    final background =
        backgroundColor ??
        (!filled
            ? colors.chip
            : destructive
            ? colors.danger
            : colors.primary);
    final foreground = foregroundColor ?? (filled ? Colors.white : colors.ink);
    final height = compact ? 44.0 : AppOverlay.buttonHeight;
    return SizedBox(
      width: compact ? null : double.infinity,
      height: height,
      child: FilledButton(
        onPressed: loading ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: background,
          disabledBackgroundColor: background.withValues(alpha: 0.72),
          foregroundColor: foreground,
          disabledForegroundColor: foreground,
          elevation: 0,
          shadowColor: Colors.transparent,
          padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 12),
          minimumSize: Size(compact ? 44 : 48, height),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(compact ? 12 : 14),
          ),
          textStyle: TextStyle(
            fontSize: compact ? 13 : 15,
            fontWeight: FontWeight.w700,
          ),
        ),
        child: loading
            ? InlineLoading(size: InlineLoadingSize.small, color: foreground)
            : Text(
                label,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
              ),
      ),
    );
  }
}

class AppSheetTextButton extends StatelessWidget {
  const AppSheetTextButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.emphasized = false,
  });

  final String label;
  final VoidCallback onPressed;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final colors = AppOverlayColors.of(context);
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: emphasized ? colors.primary : colors.secondary,
        textStyle: TextStyle(
          fontSize: 16,
          fontWeight: emphasized ? FontWeight.w600 : FontWeight.w500,
        ),
      ),
      child: Text(label),
    );
  }
}
