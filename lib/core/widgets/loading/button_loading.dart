import 'package:flutter/material.dart';

import 'inline_loading.dart';
import 'loading_theme.dart';

class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.filled = false,
    this.outlined = false,
    this.destructive = false,
    this.expand = false,
    this.icon,
    this.height = 52,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final bool filled;
  final bool outlined;
  final bool destructive;
  final bool expand;
  final IconData? icon;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = LoadingTheme.of(context);
    final enabled = onPressed != null && !loading;
    final background = destructive
        ? theme.danger
        : filled
            ? theme.primary
            : outlined
                ? Colors.transparent
                : theme.chip;
    final foreground = filled || destructive ? Colors.white : theme.ink;
    final child = AnimatedSwitcher(
      duration: LoadingTheme.fade,
      child: loading
          ? InlineLoading(
              key: const ValueKey('loading'),
              size: InlineLoadingSize.small,
              color: foreground,
            )
          : Padding(
              key: const ValueKey('label'),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 18, color: foreground),
                    const SizedBox(width: 6),
                  ],
                  if (expand)
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: foreground),
                      ),
                    )
                  else
                    Text(
                      label,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: foreground),
                    ),
                ],
              ),
            ),
    );

    final button = SizedBox(
      height: height,
      width: expand ? double.infinity : null,
      child: Material(
        color: enabled || loading ? background : background.withValues(alpha: 0.55),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: outlined ? BorderSide(color: theme.line) : BorderSide.none,
        ),
        child: InkWell(
          onTap: enabled ? onPressed : null,
          borderRadius: BorderRadius.circular(16),
          child: Center(child: child),
        ),
      ),
    );
    return button;
  }
}
