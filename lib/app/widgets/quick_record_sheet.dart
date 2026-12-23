import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

double _menuProgress(Animation<double> animation) {
  final reversing = animation.status == AnimationStatus.reverse;
  return (reversing ? Curves.easeInCubic : Curves.easeOutCubic).transform(animation.value);
}

class QuickRecordScrim extends StatelessWidget {
  const QuickRecordScrim({
    super.key,
    required this.animation,
    required this.onDismiss,
  });

  final Animation<double> animation;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final t = _menuProgress(animation);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onDismiss,
          child: ColoredBox(
            color: Color.fromRGBO(16, 24, 40, 0.16 * t),
            child: const SizedBox.expand(),
          ),
        );
      },
    );
  }
}

class QuickRecordMenu extends StatelessWidget {
  const QuickRecordMenu({
    super.key,
    required this.animation,
    required this.onRecord,
    required this.onCapture,
  });

  final Animation<double> animation;
  final VoidCallback onRecord;
  final VoidCallback onCapture;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final t = _menuProgress(animation);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, 14 * (1 - t)),
            child: Transform.scale(
              alignment: Alignment.bottomCenter,
              scale: 0.98 + 0.02 * t,
              child: QuickRecordSheet(
                onRecord: onRecord,
                onCapture: onCapture,
              ),
            ),
          ),
        );
      },
    );
  }
}

class QuickRecordSheet extends StatelessWidget {
  const QuickRecordSheet({
    super.key,
    required this.onRecord,
    required this.onCapture,
  });

  final VoidCallback onRecord;
  final VoidCallback onCapture;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(22),
            boxShadow: const [
              BoxShadow(
                color: Color(0x14101828),
                blurRadius: 24,
                offset: Offset(0, 10),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '快速记账',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.ink,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  '选择记账方式',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppTheme.muted,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _QuickRecordAction(
                        icon: Icons.edit_note_rounded,
                        title: '记一笔',
                        subtitle: '手动记录收支',
                        onTap: onRecord,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _QuickRecordAction(
                        icon: Icons.document_scanner_outlined,
                        title: '截图记账',
                        subtitle: '识别账单信息',
                        onTap: onCapture,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickRecordAction extends StatelessWidget {
  const _QuickRecordAction({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFF6F8FC),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
          child: Column(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: AppTheme.primarySoft,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: AppTheme.primary, size: 24),
              ),
              const SizedBox(height: 10),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
