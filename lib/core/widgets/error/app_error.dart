import 'package:flutter/material.dart';

import '../loading/button_loading.dart';
import '../loading/loading_theme.dart';

class AppError extends StatelessWidget {
  const AppError({
    super.key,
    required this.message,
    this.onRetry,
    this.retrying = false,
  });

  final String message;
  final VoidCallback? onRetry;
  final bool retrying;

  @override
  Widget build(BuildContext context) {
    final theme = LoadingTheme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: theme.danger.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Icon(Icons.error_outline_rounded, size: 26, color: theme.danger),
            ),
            const SizedBox(height: 14),
            Text(
              '加载失败',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: theme.ink),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, height: 1.4, color: theme.secondary),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              AppButton(
                label: '重试',
                filled: true,
                loading: retrying,
                onPressed: onRetry,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
