import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../di/providers.dart';
import '../theme/app_theme.dart';

class PrivacyToggleButton extends ConsumerWidget {
  const PrivacyToggleButton({super.key, this.color, this.compact = false});

  final Color? color;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(privacyHiddenProvider);
    return IconButton(
      tooltip: hidden ? '显示金额' : '隐藏金额',
      onPressed: () => ref.read(privacyHiddenProvider.notifier).toggle(),
      padding: compact ? EdgeInsets.zero : null,
      visualDensity: compact ? VisualDensity.compact : null,
      constraints: compact
          ? const BoxConstraints.tightFor(width: 24, height: 24)
          : null,
      style: compact
          ? IconButton.styleFrom(
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              minimumSize: const Size(24, 24),
              padding: EdgeInsets.zero,
            )
          : null,
      icon: Icon(
        hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined,
        size: compact ? 20 : 24,
        color: color ?? AppTheme.ink,
      ),
    );
  }
}
