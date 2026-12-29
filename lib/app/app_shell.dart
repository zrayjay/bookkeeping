import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../application/capture/capture_batch.dart';
import '../domain/capture/entities/capture_input.dart';
import '../domain/ledger/entities/ledger_enums.dart';
import '../infrastructure/files/camera_capture_cache.dart';
import '../infrastructure/files/capture_image_picker.dart';
import '../infrastructure/settings/device_capture_pending_store.dart';
import '../features/assets/assets_page.dart';
import '../features/charts/charts_page.dart';
import '../features/chat/chat_page.dart';
import '../features/home/home_page.dart';
import '../features/inbox/inbox_page.dart';
import '../features/record/record_page.dart';
import '../features/settings/settings_page.dart';
import '../core/widgets/loading/loading_overlay.dart';
import 'camera_pick_error.dart';
import 'di/providers.dart';
import 'theme/app_theme.dart';
import 'widgets/app_toast.dart';
import 'widgets/liquid_glass_lens.dart';
import 'widgets/quick_record_sheet.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const _tabBarHeight = 64.0;
  static const _tabBarSide = 16.0;
  static const _tabBarFloat = 10.0;
  static const _tabBarSafeOverlap = 8.0;

  int _index = 0;
  bool _capturing = false;
  bool _openingCamera = false;
  String _captureMessage = '正在识别截图';
  final _cameraCache = CameraCaptureCache();
  late final AnimationController _menuController;

  bool get _menuOpen => _menuController.value > 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _menuController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
      reverseDuration: const Duration(milliseconds: 220),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _recoverLostScreenshots();
      await _consumeIncomingCaptures();
      await _runStartupMaintenance();
      try {
        await _cameraCache.deleteEmptyFiles();
        await _cameraCache.sweepAbandonedCameraFiles();
      } catch (_) {
        // 测试环境没有临时目录插件时直接跳过。
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _menuController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _consumeIncomingCaptures();
    }
  }

  Future<void> _recoverLostScreenshots() async {
    if (_capturing || !mounted) return;
    if (!ref.read(platformCapabilitiesProvider).recoversLostPickerData) return;
    try {
      final lost = await ImagePicker().retrieveLostData();
      if (!mounted || lost.isEmpty) return;
      final files = lost.files;
      if (files != null && files.isNotEmpty) {
        await DeviceCapturePendingStore().clearCamera();
        await _ingestPickedFiles(files);
        return;
      }
      final file = lost.file;
      if (file == null) return;
      final pendingCamera = await DeviceCapturePendingStore().takeCamera();
      if (!pendingCamera || !mounted) return;
      await _ingestPickedFiles([file], sourceType: CaptureSourceType.camera);
    } catch (_) {
      // 测试环境没有选图插件时直接跳过。
    }
  }

  Future<void> _runStartupMaintenance() async {
    try {
      final posted = await ref.read(postDueRecurringBillsProvider).call(autoOnly: true);
      if (posted.isSuccess && posted.requireValue > 0 && mounted) {
        ref.read(ledgerTickProvider.notifier).bump();
        showAppToast(context, '已自动入账 ${posted.requireValue} 笔周期账', tone: AppToastTone.success);
      } else if (mounted) {
        ref.invalidate(dueRecurringBillsProvider);
      }
    } catch (_) {}
    try {
      final backup = await ref.read(runAutoBackupProvider).call();
      if (backup.isSuccess && mounted) {
        ref.read(ledgerTickProvider.notifier).bump();
        showAppToast(context, '已完成本机自动备份', tone: AppToastTone.success);
      }
    } catch (_) {}
  }

  Future<void> _consumeIncomingCaptures() async {
    if (_capturing || !mounted) return;
    try {
      final source = ref.read(incomingCaptureSourceProvider);
      final shared = await source.takeSharedImagePaths();
      if (shared.isNotEmpty) {
        await _ingestPickedFiles(
          shared.map(XFile.new).toList(),
          sourceType: CaptureSourceType.share,
        );
      }
    } catch (_) {
      // 测试环境没有分享通道时直接跳过。
    }
  }

  Future<void> _recognizeLatestScreenshot() async {
    if (_capturing) return;
    try {
      final source = ref.read(incomingCaptureSourceProvider);
      final pasted = await source.takePasteboardImagePath();
      final latest = pasted ?? await source.latestRecentScreenshotPath();
      if (latest == null || latest.isEmpty) {
        if (!mounted) return;
        showAppToast(context, '没有找到刚刚的截图，请先截屏或复制图片', tone: AppToastTone.info);
        return;
      }
      await _ingestPickedFiles(
        [XFile(latest)],
        sourceType: CaptureSourceType.share,
      );
    } catch (_) {
      if (!mounted) return;
      showAppToast(context, '读取最新截图失败', tone: AppToastTone.error);
    }
  }

  Future<void> _recognizeScreenshot() async {
    if (_capturing) return;
    final picker = ImagePicker();
    final files = await pickCaptureScreenshots(
      picker,
      limit: CaptureBatchSummary.maxBatchSize,
    );
    if (files.isEmpty) {
      return;
    }
    await _ingestPickedFiles(files);
  }

  Future<void> _recognizeCamera() async {
    if (_capturing || _openingCamera) return;
    _openingCamera = true;
    final pending = DeviceCapturePendingStore();
    await pending.markCamera();
    try {
      final file = await pickCapturePhoto(ImagePicker());
      if (file == null) {
        await pending.clearCamera();
        await _cameraCache.deleteEmptyFiles();
        return;
      }
      await _ingestPickedFiles([file], sourceType: CaptureSourceType.camera);
      await pending.clearCamera();
    } catch (error) {
      await pending.clearCamera();
      await _cameraCache.deleteEmptyFiles();
      if (!mounted) return;
      showAppToast(context, cameraPickErrorMessage(error), tone: AppToastTone.error);
    } finally {
      _openingCamera = false;
    }
  }

  Future<void> _ingestPickedFiles(
    List<XFile> files, {
    CaptureSourceType sourceType = CaptureSourceType.gallery,
  }) async {
    final fromCamera = sourceType == CaptureSourceType.camera;
    final fromShare = sourceType == CaptureSourceType.share;
    if (_capturing || files.isEmpty) {
      if (fromCamera) {
        for (final file in files) {
          await _cameraCache.deleteIfExists(file.path);
        }
      }
      return;
    }
    final progressLabel = fromCamera
        ? '正在识别照片'
        : fromShare
            ? '正在识别分享图片'
            : '正在识别截图';
    final skipped = files.length > CaptureBatchSummary.maxBatchSize
        ? files.length - CaptureBatchSummary.maxBatchSize
        : 0;
    final selected = files.take(CaptureBatchSummary.maxBatchSize).toList();
    setState(() {
      _capturing = true;
      _captureMessage = selected.length == 1 ? progressLabel : '$progressLabel 1/${selected.length}';
    });
    try {
      final inputs = <CaptureInput>[];
      var unreadable = 0;
      for (final file in selected) {
        try {
          if (fromCamera) {
            await _cameraCache.waitUntilReady(file.path);
          }
          final bytes = await File(file.path).readAsBytes();
          if (bytes.isEmpty) {
            unreadable += 1;
            continue;
          }
          inputs.add(
            CaptureInput(
              sourceType: sourceType,
              imagePath: file.path,
              capturedAt: DateTime.now(),
              fingerprint: sha256.convert(bytes).toString(),
            ),
          );
        } catch (_) {
          unreadable += 1;
        }
      }
      final summary = await ref.read(ingestCaptureBatchProvider).call(
            inputs,
            unreadable: unreadable,
            skipped: skipped,
            camera: fromCamera,
            onProgress: (current, total) {
              if (!mounted) return;
              setState(() {
                _captureMessage = total <= 1 ? progressLabel : '$progressLabel $current/$total';
              });
            },
          );
      if (!mounted) return;
      ref.read(ledgerTickProvider.notifier).bump();
      showAppToast(
        context,
        summary.message,
        tone: summary.hasDrafts ? AppToastTone.info : AppToastTone.success,
      );
      if (summary.hasDrafts) {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const InboxPage()),
        );
      }
    } catch (error) {
      if (!mounted) return;
      final failLabel = fromCamera ? '拍照识别失败' : '截图识别失败';
      showAppToast(context, '$failLabel：$error', tone: AppToastTone.error);
    } finally {
      if (fromCamera) {
        for (final file in selected) {
          await _cameraCache.deleteIfExists(file.path);
        }
        await _cameraCache.deleteEmptyFiles();
      }
      if (mounted) {
        setState(() {
          _capturing = false;
          _captureMessage = '正在识别截图';
        });
      }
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
    if (_capturing) return;
    await _closeMenu();
    if (!mounted) return;
    await _recognizeScreenshot();
  }

  Future<void> _chooseCamera() async {
    if (_capturing) return;
    await _closeMenu();
    if (!mounted) return;
    await _recognizeCamera();
  }

  Future<void> _chooseLatestScreenshot() async {
    if (_capturing) return;
    await _closeMenu();
    if (!mounted) return;
    await _recognizeLatestScreenshot();
  }

  Future<void> _chooseChat() async {
    await _closeMenu();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const ChatPage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pendingCount = ref.watch(draftsProvider).asData?.value.length ?? 0;
    final modelReady = ref.watch(modelSettingsProvider).asData?.value.isReady == true;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final tabBarBottom = bottomInset <= 0
        ? _tabBarFloat
        : math.max(_tabBarFloat, bottomInset - _tabBarSafeOverlap);
    final pages = [
      HomePage(
        pendingCount: pendingCount,
        visible: _index == 0,
        onOpenInbox: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const InboxPage()),
          );
        },
        onOpenAnalysis: (type) {
          ref.read(analysisLaunchProvider.notifier).open(
                month: ref.read(selectedMonthProvider),
                type: type,
              );
          setState(() => _index = 1);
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
        message: _captureMessage,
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
                  child: KeyedSubtree(
                    key: const Key('app-tab-bar'),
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
                      onCamera: _chooseCamera,
                      onLatestScreenshot: _chooseLatestScreenshot,
                      onChat: modelReady ? _chooseChat : null,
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

class _AppTabBar extends StatefulWidget {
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
  State<_AppTabBar> createState() => _AppTabBarState();
}

class _AppTabBarState extends State<_AppTabBar> with SingleTickerProviderStateMixin {
  static final _spring = SpringDescription.withDurationAndBounce(
    duration: const Duration(milliseconds: 420),
    bounce: 0.18,
  );

  late final AnimationController _lensController;
  double _fromSlot = 0;
  double _toSlot = 0;

  int get _selectedSlot {
    if (widget.menuOpen) return 2;
    return switch (widget.index) {
      0 => 0,
      1 => 1,
      2 => 3,
      _ => 4,
    };
  }

  double get _slot {
    final t = _lensController.value.clamp(0.0, 1.18);
    return _fromSlot + (_toSlot - _fromSlot) * t;
  }

  @override
  void initState() {
    super.initState();
    _fromSlot = _selectedSlot.toDouble();
    _toSlot = _fromSlot;
    _lensController = AnimationController.unbounded(vsync: this, value: 1);
  }

  @override
  void didUpdateWidget(covariant _AppTabBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = _selectedSlot.toDouble();
    if (next == _toSlot) return;
    _fromSlot = _slot;
    _toSlot = next;
    if (MediaQuery.disableAnimationsOf(context)) {
      _lensController.value = 1;
      return;
    }
    _lensController.animateWith(
      SpringSimulation(_spring, 0, 1, _lensController.velocity),
    );
  }

  @override
  void dispose() {
    _lensController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const trackRadius = 22.0;
    const lensInset = 7.0;
    const lensRadius = trackRadius - lensInset;
    final radius = BorderRadius.circular(trackRadius);
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: RoundedSuperellipseBorder(borderRadius: radius),
        shadows: const [
          BoxShadow(
            color: Color(0x14101828),
            blurRadius: 20,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: ClipRSuperellipse(
        borderRadius: radius,
        child: SizedBox(
          height: widget.height,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final slotWidth = constraints.maxWidth / 5;
              final lensWidth = slotWidth - lensInset * 2;
              final lensHeight = widget.height - lensInset * 2;
              return AnimatedBuilder(
                animation: _lensController,
                builder: (context, _) {
                  final travel = (_toSlot - _fromSlot).abs();
                  final speed = _lensController.velocity.abs();
                  final stretch = (speed * 0.045 * travel.clamp(0.0, 2.0)).clamp(0.0, 0.12);
                  final stretchX = 1 + stretch;
                  final stretchY = 1 - stretch * 0.55;
                  final centerX = (_slot + 0.5) * slotWidth;
                  return Stack(
                    children: [
                      Positioned.fill(
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                          child: DecoratedBox(
                            decoration: ShapeDecoration(
                              color: const Color(0x8CFFFFFF),
                              shape: RoundedSuperellipseBorder(
                                borderRadius: radius,
                                side: const BorderSide(color: Color(0xB3FFFFFF)),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        key: const ValueKey('liquid-glass-lens'),
                        left: centerX - lensWidth / 2,
                        top: lensInset,
                        width: lensWidth,
                        height: lensHeight,
                        child: LiquidGlassLens(
                          stretchX: stretchX,
                          stretchY: stretchY,
                          enableShader: !_lensController.isAnimating,
                          borderRadius: lensRadius,
                        ),
                      ),
                      Row(
                        children: [
                          _TabItem(icon: Icons.home_outlined, selectedIcon: Icons.home_rounded, label: '首页', selected: !widget.menuOpen && widget.index == 0, badge: widget.pendingCount, onTap: () => widget.onSelect(0)),
                          _TabItem(icon: Icons.pie_chart_outline_rounded, selectedIcon: Icons.pie_chart_rounded, label: '分析', selected: !widget.menuOpen && widget.index == 1, onTap: () => widget.onSelect(1)),
                          _TabItem(
                            icon: Icons.add_circle_outline,
                            selectedIcon: Icons.add_circle_rounded,
                            label: '记账',
                            selected: widget.menuOpen,
                            loading: widget.capturing,
                            onTap: widget.onCenterTap ?? () {},
                          ),
                          _TabItem(icon: Icons.account_balance_wallet_outlined, selectedIcon: Icons.account_balance_wallet_rounded, label: '资产', selected: !widget.menuOpen && widget.index == 2, onTap: () => widget.onSelect(2)),
                          _TabItem(icon: Icons.person_outline_rounded, selectedIcon: Icons.person_rounded, label: '我的', selected: !widget.menuOpen && widget.index == 3, onTap: () => widget.onSelect(3)),
                        ],
                      ),
                    ],
                  );
                },
              );
            },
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
    final color = selected ? AppTheme.primary : const Color(0xFF8B93A1);
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(15),
        child: TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: color),
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          builder: (context, animatedColor, _) {
            final tint = animatedColor ?? color;
            return Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedScale(
                  scale: selected ? 1.06 : 1,
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  child: Badge(
                    isLabelVisible: badge > 0,
                    backgroundColor: AppTheme.expense,
                    label: Text('$badge'),
                    child: loading
                        ? SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(strokeWidth: 2.2, color: tint),
                          )
                        : Icon(selected ? selectedIcon : icon, color: tint, size: 24),
                  ),
                ),
                const SizedBox(height: 3),
                AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  style: TextStyle(
                    fontSize: 10,
                    height: 1,
                    color: tint,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                  child: Text(label),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

