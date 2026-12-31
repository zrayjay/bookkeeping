import 'package:flutter/material.dart';

import 'loading_theme.dart';
import 'skeleton_loading.dart';

class PageLoading extends StatelessWidget {
  const PageLoading({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SkeletonLoading(child: child);
  }
}

class HomeHeroSkeleton extends StatelessWidget {
  const HomeHeroSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = LoadingTheme.of(context);
    return PageLoading(
      child: Container(
        height: 148,
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: theme.primary.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(24),
        ),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SkeletonBone(width: 64, height: 12),
            SizedBox(height: 12),
            SkeletonBone(width: 160, height: 32, radius: 10),
            Spacer(),
            Row(
              children: [
                Expanded(child: SkeletonBone(height: 12)),
                SizedBox(width: 16),
                Expanded(child: SkeletonBone(height: 12)),
                SizedBox(width: 16),
                Expanded(child: SkeletonBone(height: 12)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class HomePageSkeleton extends StatelessWidget {
  const HomePageSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const Column(
      children: [
        HomeHeroSkeleton(),
        SizedBox(height: 16),
        SkeletonList(itemCount: 3, padding: EdgeInsets.zero),
      ],
    );
  }
}

class ChartsPageSkeleton extends StatelessWidget {
  const ChartsPageSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = LoadingTheme.of(context);
    return PageLoading(
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          Container(
            height: 340,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: theme.surface,
              borderRadius: BorderRadius.circular(22),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBone(width: 88, height: 12),
                SizedBox(height: 12),
                SkeletonBone(width: 140, height: 28, radius: 10),
                SizedBox(height: 24),
                Expanded(child: SkeletonBone(height: 140, radius: 16)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const SkeletonList(itemCount: 3, padding: EdgeInsets.zero),
        ],
      ),
    );
  }
}

class AssetsPageSkeleton extends StatelessWidget {
  const AssetsPageSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = LoadingTheme.of(context);
    return PageLoading(
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          20,
          MediaQuery.paddingOf(context).top + 16,
          20,
          24,
        ),
        children: [
          const SkeletonBone(width: 72, height: 28, radius: 10),
          const SizedBox(height: 16),
          Container(
            height: 124,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: theme.ink.withValues(alpha: 0.88),
              borderRadius: BorderRadius.circular(22),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBone(width: 56, height: 12),
                SizedBox(height: 12),
                SkeletonBone(width: 148, height: 28, radius: 10),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const SkeletonList(itemCount: 3, padding: EdgeInsets.zero),
        ],
      ),
    );
  }
}

class BillsPageSkeleton extends StatelessWidget {
  const BillsPageSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = LoadingTheme.of(context);
    return PageLoading(
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          const Row(
            children: [
              SkeletonBone(width: 72, height: 20),
              SizedBox(width: 12),
              Expanded(child: SkeletonBone(height: 36, radius: 14)),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            height: 148,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: theme.surface,
              borderRadius: BorderRadius.circular(22),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBone(width: 72, height: 16),
                SizedBox(height: 16),
                SkeletonBone(width: 140, height: 32, radius: 10),
                SizedBox(height: 18),
                SkeletonBone(height: 12),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const SkeletonList(itemCount: 5, padding: EdgeInsets.zero),
        ],
      ),
    );
  }
}

/// 月账单详情页的骨架：最上面是概览卡片，下面是各板块。
class MonthlyReportPageSkeleton extends StatelessWidget {
  const MonthlyReportPageSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = LoadingTheme.of(context);
    return PageLoading(
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        children: [
          Container(
            height: 236,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: theme.surface,
              borderRadius: BorderRadius.circular(22),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBone(width: 60, height: 12),
                SizedBox(height: 8),
                SkeletonBone(width: 160, height: 24, radius: 8),
                SizedBox(height: 22),
                SkeletonBone(height: 8, radius: 4),
                SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(child: SkeletonBone(height: 40)),
                    SizedBox(width: 16),
                    Expanded(child: SkeletonBone(height: 40)),
                  ],
                ),
                SizedBox(height: 8),
                SkeletonBone(height: 1, radius: 0),
                SizedBox(height: 16),
                SkeletonBone(height: 14),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const SkeletonList(itemCount: 3, padding: EdgeInsets.zero),
        ],
      ),
    );
  }
}

/// 支出排行页的骨架：一行行的账单。
class ExpenseRankingPageSkeleton extends StatelessWidget {
  const ExpenseRankingPageSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return PageLoading(
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        children: const [
          SizedBox(height: 4),
          SkeletonList(itemCount: 6, padding: EdgeInsets.zero),
        ],
      ),
    );
  }
}

class FormPageSkeleton extends StatelessWidget {
  const FormPageSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = LoadingTheme.of(context);
    return PageLoading(
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        children: [
          const SkeletonBone(height: 14),
          const SizedBox(height: 8),
          const SkeletonBone(width: 220, height: 14),
          const SizedBox(height: 20),
          Container(
            height: 72,
            decoration: BoxDecoration(
              color: theme.surface,
              borderRadius: BorderRadius.circular(18),
            ),
          ),
          const SizedBox(height: 18),
          const SkeletonBone(width: 48, height: 12),
          const SizedBox(height: 10),
          const Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              SkeletonBone(width: 72, height: 32, radius: 14),
              SkeletonBone(width: 88, height: 32, radius: 14),
              SkeletonBone(width: 64, height: 32, radius: 14),
            ],
          ),
          const SizedBox(height: 16),
          const SkeletonBone(height: 52, radius: 16),
          const SizedBox(height: 12),
          const SkeletonBone(height: 52, radius: 16),
        ],
      ),
    );
  }
}

class SheetLoading extends StatelessWidget {
  const SheetLoading({super.key, this.height = 168});

  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: const PageLoading(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SkeletonBone(height: 14),
            SizedBox(height: 12),
            SkeletonBone(width: 180, height: 14),
            SizedBox(height: 20),
            SkeletonBone(height: 48, radius: 14),
            SizedBox(height: 12),
            SkeletonBone(height: 48, radius: 14),
          ],
        ),
      ),
    );
  }
}
