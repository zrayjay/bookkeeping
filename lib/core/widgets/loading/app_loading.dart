import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/load_status.dart';
import '../empty/app_empty.dart';
import '../error/app_error.dart';
import 'app_refresh.dart';
import 'inline_loading.dart';
import 'loading_theme.dart';
import 'page_loading.dart';

export '../../state/load_status.dart';
export '../empty/app_empty.dart';
export '../error/app_error.dart';
export 'app_refresh.dart';
export 'button_loading.dart';
export 'inline_loading.dart';
export 'loading_overlay.dart';
export 'loading_theme.dart';
export 'page_loading.dart';
export 'skeleton_loading.dart';

class DelayedLoading extends StatefulWidget {
  const DelayedLoading({
    super.key,
    required this.loading,
    required this.placeholder,
    required this.child,
    this.delay = Duration.zero,
    this.minVisible = LoadingTheme.minVisible,
  });

  final bool loading;
  final Widget placeholder;
  final Widget child;
  final Duration delay;
  final Duration minVisible;

  @override
  State<DelayedLoading> createState() => _DelayedLoadingState();
}

class _DelayedLoadingState extends State<DelayedLoading> {
  Timer? _delayTimer;
  Timer? _minTimer;
  bool _showPlaceholder = false;
  DateTime? _shownAt;

  @override
  void initState() {
    super.initState();
    if (widget.loading && widget.delay == Duration.zero) {
      _showPlaceholder = true;
      _shownAt = DateTime.now();
    } else {
      _sync(widget.loading);
    }
  }

  @override
  void didUpdateWidget(covariant DelayedLoading oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.loading != widget.loading) {
      _sync(widget.loading);
    }
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    _minTimer?.cancel();
    super.dispose();
  }

  void _sync(bool loading) {
    if (loading) {
      _minTimer?.cancel();
      if (_showPlaceholder) return;
      _delayTimer?.cancel();
      _delayTimer = Timer(widget.delay, () {
        if (!mounted || !widget.loading) return;
        setState(() {
          _showPlaceholder = true;
          _shownAt = DateTime.now();
        });
      });
      return;
    }

    _delayTimer?.cancel();
    if (!_showPlaceholder) return;
    final shownAt = _shownAt ?? DateTime.now();
    final elapsed = DateTime.now().difference(shownAt);
    final remain = widget.minVisible - elapsed;
    if (remain <= Duration.zero) {
      setState(() {
        _showPlaceholder = false;
        _shownAt = null;
      });
      return;
    }
    _minTimer?.cancel();
    _minTimer = Timer(remain, () {
      if (!mounted) return;
      setState(() {
        _showPlaceholder = false;
        _shownAt = null;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: LoadingTheme.fade,
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      child: _showPlaceholder
          ? KeyedSubtree(key: const ValueKey('loading'), child: widget.placeholder)
          : KeyedSubtree(key: const ValueKey('content'), child: widget.child),
    );
  }
}

class AsyncContent<T> extends StatelessWidget {
  const AsyncContent({
    super.key,
    required this.value,
    required this.builder,
    required this.skeleton,
    required this.onRetry,
    this.isEmpty,
    this.empty,
  });

  final AsyncValue<T> value;
  final Widget Function(T data) builder;
  final Widget skeleton;
  final VoidCallback onRetry;
  final bool Function(T data)? isEmpty;
  final Widget? empty;

  @override
  Widget build(BuildContext context) {
    if (value.hasError && !value.hasValue) {
      return AppError(
        message: '${value.error}',
        onRetry: onRetry,
      );
    }

    final data = value.hasValue ? value.requireValue : null;
    if (data == null) {
      return skeleton;
    }

    if (isEmpty?.call(data) == true) {
      return empty ??
          const AppEmpty(
            icon: Icons.inbox_outlined,
            title: '暂无数据',
            message: '这里还没有内容。',
          );
    }

    return DelayedLoading(
      loading: false,
      placeholder: skeleton,
      child: builder(data),
    );
  }
}

LoadStatus statusOf<T>(AsyncValue<T> value, {bool Function(T data)? isEmpty, bool loadingMore = false}) {
  if (loadingMore) return LoadStatus.loadingMore;
  if (value.hasError && !value.hasValue) return LoadStatus.error;
  if (!value.hasValue) return value.isLoading ? LoadStatus.loading : LoadStatus.idle;
  if (value.isLoading) return LoadStatus.refreshing;
  final data = value.requireValue;
  if (isEmpty?.call(data) == true) return LoadStatus.empty;
  return LoadStatus.success;
}

class RefreshScaffold extends StatelessWidget {
  const RefreshScaffold({
    super.key,
    required this.onRefresh,
    required this.child,
  });

  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AppRefresh(
      onRefresh: onRefresh,
      child: child,
    );
  }
}

class LoadMoreFooter extends StatelessWidget {
  const LoadMoreFooter({
    super.key,
    required this.status,
    this.onRetry,
  });

  final LoadStatus status;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = LoadingTheme.of(context);
    if (status == LoadStatus.loadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(child: InlineLoading(size: InlineLoadingSize.small)),
      );
    }
    if (status == LoadStatus.error) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Center(
          child: TextButton(
            onPressed: onRetry,
            child: Text('加载失败，点击重试', style: TextStyle(color: theme.danger)),
          ),
        ),
      );
    }
    if (status == LoadStatus.empty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: Text('没有更多了', style: TextStyle(fontSize: 11, color: theme.muted)),
        ),
      );
    }
    return const SizedBox(height: 12);
  }
}

class RegionLoading extends StatelessWidget {
  const RegionLoading({
    super.key,
    required this.loading,
    required this.child,
    this.label = '更新中',
  });

  final bool loading;
  final Widget child;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (loading)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: InlineLoadingLabel(label: label),
          ),
        child,
      ],
    );
  }
}

class SheetAsyncBody extends StatelessWidget {
  const SheetAsyncBody({
    super.key,
    required this.loading,
    required this.child,
    this.error,
    this.onRetry,
  });

  final bool loading;
  final Widget child;
  final String? error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    if (error != null) {
      return AppError(message: error!, onRetry: onRetry);
    }
    return DelayedLoading(
      loading: loading,
      placeholder: const SheetLoading(),
      child: child,
    );
  }
}
