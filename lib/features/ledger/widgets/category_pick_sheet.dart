import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/category_visuals.dart';
import '../../../app/widgets/app_overlays.dart';
import '../../../domain/ledger/entities/category.dart';

class CategoryPickResult {
  const CategoryPickResult({
    required this.category,
    required this.rememberMerchants,
  });

  final Category category;
  final bool rememberMerchants;
}

class CategoryPickSheet extends StatefulWidget {
  const CategoryPickSheet({super.key, required this.categories});

  final List<Category> categories;

  @override
  State<CategoryPickSheet> createState() => _CategoryPickSheetState();
}

class _CategoryPickSheetState extends State<CategoryPickSheet> {
  String? _categoryId;
  bool _rememberMerchants = false;

  @override
  Widget build(BuildContext context) {
    return AppSheetScaffold(
      title: '选择分类',
      scrollable: true,
      footer: Column(
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('同时记住这些商户以后用这个分类'),
            value: _rememberMerchants,
            onChanged: (value) => setState(() => _rememberMerchants = value),
          ),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _categoryId == null
                  ? null
                  : () {
                      final category = widget.categories.firstWhere(
                        (item) => item.id == _categoryId,
                      );
                      Navigator.of(context).pop(
                        CategoryPickResult(
                          category: category,
                          rememberMerchants: _rememberMerchants,
                        ),
                      );
                    },
              child: const Text('下一步'),
            ),
          ),
        ],
      ),
      child: GridView.count(
        crossAxisCount: 4,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 1.22,
        children: [
          for (final item in widget.categories)
            InkWell(
              onTap: () => setState(() => _categoryId = item.id),
              borderRadius: BorderRadius.circular(16),
              child: Container(
                decoration: BoxDecoration(
                  color: _categoryId == item.id ? AppTheme.primarySoft : AppTheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: _categoryId == item.id ? AppTheme.primary : AppTheme.line,
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      categoryVisual(item.id, iconKey: item.iconKey).icon,
                      color: categoryVisual(item.id, iconKey: item.iconKey).tint,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
