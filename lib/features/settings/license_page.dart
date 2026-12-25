import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme/app_theme.dart';
import '../../core/widgets/error/app_error.dart';
import '../../core/widgets/loading/skeleton_loading.dart';
import 'license_document.dart';

class AppLicensePage extends StatefulWidget {
  const AppLicensePage({super.key});

  @override
  State<AppLicensePage> createState() => _AppLicensePageState();
}

class _AppLicensePageState extends State<AppLicensePage> {
  late final Future<String> _license = rootBundle.loadString('LICENSE');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.canvas,
      appBar: AppBar(title: const Text('使用许可')),
      body: FutureBuilder<String>(
        future: _license,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return AppError(
              message: '许可文本加载失败',
              onRetry: () => setState(() {}),
            );
          }
          if (!snapshot.hasData) {
            return const SkeletonList();
          }
          final blocks = parseLicenseDocument(snapshot.requireData);
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: [
              const Text(
                '本应用仅授权非商业使用。个人学习、研究和自用可以；未经许可，不能用于商业产品、销售或营利服务。',
                style: TextStyle(color: AppTheme.secondary, height: 1.5),
              ),
              const SizedBox(height: 16),
              Material(
                color: AppTheme.surface,
                borderRadius: BorderRadius.circular(20),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < blocks.length; i++) ...[
                        if (i > 0) SizedBox(height: _gapBefore(blocks[i])),
                        _LicenseBlockView(block: blocks[i]),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  double _gapBefore(LicenseBlock block) {
    return switch (block.kind) {
      LicenseBlockKind.title => 0,
      LicenseBlockKind.heading => 18,
      LicenseBlockKind.notice => 0,
      LicenseBlockKind.paragraph => 10,
      LicenseBlockKind.quote => 10,
    };
  }
}

class _LicenseBlockView extends StatelessWidget {
  const _LicenseBlockView({required this.block});

  final LicenseBlock block;

  @override
  Widget build(BuildContext context) {
    switch (block.kind) {
      case LicenseBlockKind.notice:
        return _rich(
          block.text,
          const TextStyle(color: AppTheme.muted, fontSize: 12, height: 1.5),
        );
      case LicenseBlockKind.title:
        return _rich(
          block.text,
          const TextStyle(
            color: AppTheme.ink,
            fontSize: 18,
            fontWeight: FontWeight.w800,
            height: 1.3,
          ),
        );
      case LicenseBlockKind.heading:
        return _rich(
          block.text,
          const TextStyle(
            color: AppTheme.ink,
            fontSize: 16,
            fontWeight: FontWeight.w700,
            height: 1.35,
          ),
        );
      case LicenseBlockKind.quote:
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            color: AppTheme.chip,
            borderRadius: BorderRadius.circular(12),
          ),
          child: _rich(
            block.text,
            const TextStyle(color: AppTheme.secondary, fontSize: 12, height: 1.5),
          ),
        );
      case LicenseBlockKind.paragraph:
        return _rich(
          block.text,
          const TextStyle(color: AppTheme.ink, fontSize: 14, height: 1.55),
        );
    }
  }

  Widget _rich(String text, TextStyle style) {
    return SelectableText.rich(
      TextSpan(
        style: style,
        children: [
          for (final part in parseLicenseInline(text))
            TextSpan(
              text: part.text,
              style: style.copyWith(
                fontWeight: part.bold ? FontWeight.w700 : style.fontWeight,
                fontFamily: part.code ? 'Courier' : style.fontFamily,
                fontFamilyFallback: part.code ? const ['Menlo', 'monospace'] : null,
                color: part.link ? AppTheme.primary : style.color,
              ),
            ),
        ],
      ),
    );
  }
}
