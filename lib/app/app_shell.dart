import 'dart:io';
import 'dart:ui';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../domain/capture/entities/capture_input.dart';
import '../domain/ledger/entities/ledger_enums.dart';
import '../features/assets/assets_page.dart';
import '../features/charts/charts_page.dart';
import '../features/home/home_page.dart';
import '../features/inbox/inbox_page.dart';
import '../features/record/record_page.dart';
import '../features/settings/settings_page.dart';
import '../core/widgets/loading/loading_overlay.dart';
import 'di/providers.dart';
import 'theme/app_theme.dart';
import 'widgets/quick_record_sheet.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> with SingleTickerProviderStateMixin {
  static const _tabBarHeight = 64.0;
  static const _tabBarSide = 16.0;
  static const _tabBarFloat = 10.0;

  int _index = 0;
  bool _capturing = false;
  late final AnimationController _menuController;

  bool get _menuOpen => _menuController.value > 0;

  @override
  void initState() {
    super.initState();
    _menuController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
      reverseDuration: const Duration(milliseconds: 220),
    );
  }

  @override
  void dispose() {
    _menuController.dispose();
    super.dispose();
  }

  Future<void> _recognizeScreenshot() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(source: ImageSource.gallery);
    if (file == null) {
      return;
    }
    setState(() => _capturing = true);
    try {
      final bytes = await File(file.path).readAsBytes();
      final fingerprint = sha256.convert(bytes).toString();
      final result = await ref.read(ingestCaptureProvider).call(
            CaptureInput(
              sourceType: CaptureSourceType.gallery,
              imagePath: file.path,
              capturedAt: DateTime.now(),
              fingerprint: fingerprint,
            ),
          );
      if (!mounted) return;
      ref.read(ledgerTickProvider.notifier).bump();
      final message = result.fold(
        (value) => value.transaction != null
            ? '已记 ${value.transaction!.amount.formatYuan()} · ${value.transaction!.merchant}'
            : '已放入待确认：${value.draft!.reason}',
        (failure) => failure.message,
      );
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      if (result.isSuccess && result.requireValue.draft != null) {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const InboxPage()),
        );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('截图读取失败：$error')));
    } finally {
      if (mounted) setState(() => _capturing = false);
    }
  }

  Future<void> _openRecord() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const RecordPage()),
    );
  }

  Future<void> _toggleMenu() async {
    if (_capturing) return;
    if (_menuController.isAnimating) return;
    if (_menuOpen) {
      await _menuController.reverse();
    } else {
      await _menuController.forward();
    }
    if (mounted) setState(() {});
  }

  Future<void> _closeMenu() async {
    if (!_menuOpen && !_menuController.isAnimating) return;
    await _menuController.reverse();
    if (mounted) setState(() {});
  }

  Future<void> _selectTab(int value) async {
    await _closeMenu();
    if (!mounted) return;
    setState(() => _index = value);
  }

  Future<void> _chooseRecord() async {
    await _closeMenu();
    if (!mounted) return;
    await _openRecord();
  }

  Future<void> _chooseCapture() async {
    await _closeMenu();
    if (!mounted) return;
    await _recognizeScreenshot();
  }

  @override
  Widget build(BuildContext context) {
    final pendingCount = ref.watch(draftsProvider).asData?.value.length ?? 0;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final tabBarBottom = bottomInset + _tabBarFloat;
    final pages = [
      HomePage(
        pendingCount: pendingCount,
        onOpenInbox: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const InboxPage()),
          );
        },
      ),
      ChartsPage(
        onOpenMonth: (month) {
          ref.read(selectedMonthProvider.notifier).setMonth(month);
          setState(() => _index = 0);
        },
      ),
      AssetsPage(
        onOpenMonth: (month) {
          ref.read(selectedMonthProvider.notifier).setMonth(month);
          setState(() => _index = 0);
        },
      ),
      const SettingsPage(),
    ];

    return Scaffold(
      backgroundColor: AppTheme.canvas,
      body: LoadingOverlay(
        visible: _capturing,
        message: '正在识别截图',
        child: AnimatedBuilder(
          animation: _menuController,
          builder: (context, _) {
            return Stack(
              children: [
                Positioned.fill(
                  child: IndexedStack(index: _index, children: pages),
                ),
                if (_menuController.value > 0)
                  Positioned.fill(
                    child: QuickRecordScrim(
                      animation: _menuController,
                      onDismiss: _closeMenu,
                    ),
                  ),
                Positioned(
                  left: _tabBarSide,
                  right: _tabBarSide,
                  bottom: tabBarBottom,
                  child: _AppTabBar(
                    index: _index,
                    pendingCount: pendingCount,
                    height: _tabBarHeight,
                    menuOpen: _menuOpen,
                    capturing: _capturing,
                    onSelect: _selectTab,
                    onCenterTap: _capturing ? null : _toggleMenu,
                  ),
                ),
                if (_menuController.value > 0)
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: tabBarBottom + _tabBarHeight + 12,
                    child: QuickRecordMenu(
                      animation: _menuController,
                      onRecord: _chooseRecord,
                      onCapture: _chooseCapture,
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _AppTabBar extends StatelessWidget {
  const _AppTabBar({
    required this.index,
    required this.pendingCount,
    required this.height,
    required this.menuOpen,
    required this.capturing,
    required this.onSelect,
    required this.onCenterTap,
  });

  final int index;
  final int pendingCount;
  final double height;
  final bool menuOpen;
  final bool capturing;
  final ValueChanged<int> onSelect;
  final VoidCallback? onCenterTap;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(32),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14101828),
            blurRadius: 20,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(32),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0x66FFFFFF),
              borderRadius: BorderRadius.circular(32),
              border: Border.all(color: const Color(0x99FFFFFF)),
            ),
            child: SizedBox(
              height: height,
              child: Row(
                children: [
                  _TabItem(icon: Icons.home_outlined, selectedIcon: Icons.home_rounded, label: '首页', selected: !menuOpen && index == 0, badge: pendingCount, onTap: () => onSelect(0)),
                  _TabItem(icon: Icons.pie_chart_outline_rounded, selectedIcon: Icons.pie_chart_rounded, label: '分析', selected: !menuOpen && index == 1, onTap: () => onSelect(1)),
                  _TabItem(
                    icon: Icons.add_circle_outline,
                    selectedIcon: Icons.add_circle_rounded,
                    label: '记账',
                    selected: menuOpen,
                    loading: capturing,
                    onTap: onCenterTap ?? () {},
                  ),
                  _TabItem(icon: Icons.account_balance_wallet_outlined, selectedIcon: Icons.account_balance_wallet_rounded, label: '资产', selected: !menuOpen && index == 2, onTap: () => onSelect(2)),
                  _TabItem(icon: Icons.person_outline_rounded, selectedIcon: Icons.person_rounded, label: '我的', selected: !menuOpen && index == 3, onTap: () => onSelect(3)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TabItem extends StatelessWidget {
  const _TabItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badge = 0,
    this.loading = false,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int badge;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppTheme.ink : const Color(0xFF8B93A1);
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Badge(
              isLabelVisible: badge > 0,
              backgroundColor: AppTheme.expense,
              label: Text('$badge'),
              child: loading
                  ? SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2.2, color: color),
                    )
                  : Icon(selected ? selectedIcon : icon, color: color, size: 24),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                height: 1,
                color: color,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

