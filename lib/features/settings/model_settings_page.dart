import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/di/providers.dart';
import '../../core/logging/app_log.dart';
import '../../app/theme/app_overlay_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/widgets/app_overlays.dart';
import '../../app/widgets/app_toast.dart';
import '../../core/widgets/error/app_error.dart';
import '../../core/widgets/loading/button_loading.dart';
import '../../core/widgets/loading/page_loading.dart';
import '../../domain/capture/entities/model_settings.dart';
import '../../domain/capture/entities/model_vendor.dart';

class ModelSettingsPage extends ConsumerStatefulWidget {
  const ModelSettingsPage({super.key});

  @override
  ConsumerState<ModelSettingsPage> createState() => _ModelSettingsPageState();
}

class _ModelSettingsPageState extends ConsumerState<ModelSettingsPage> {
  final _baseUrl = TextEditingController();
  final _apiKey = TextEditingController();
  final _apiKeyFocus = FocusNode();
  bool _enabled = false;
  bool _loading = true;
  bool _saving = false;
  bool _fetching = false;
  bool _clearing = false;
  bool _loadFailed = false;
  bool _obscureKey = true;
  String _vendorId = ModelVendors.all.first.id;
  String _selectedModel = '';
  String? _error;
  List<String> _models = const [];

  ModelVendor get _vendor => ModelVendors.byId(_vendorId);

  bool get _busy => _saving || _fetching || _clearing;

  bool get _showEndpointField {
    if (_vendorId == ModelVendors.customId || _vendorId == 'ollama') {
      return true;
    }
    final expected = ref.read(modelEndpointPolicyProvider).defaultBaseUrl(_vendor);
    final current = _baseUrl.text.trim();
    return current.isNotEmpty && current != expected;
  }

  @override
  void initState() {
    super.initState();
    _apiKeyFocus.addListener(_onApiKeyFocusChange);
    _load();
  }

  @override
  void dispose() {
    _apiKeyFocus.removeListener(_onApiKeyFocusChange);
    _apiKeyFocus.dispose();
    _baseUrl.dispose();
    _apiKey.dispose();
    super.dispose();
  }

  void _onApiKeyFocusChange() {
    if (_apiKeyFocus.hasFocus) return;
    _commitApiKey();
  }

  Future<void> _commitApiKey() async {
    if (_apiKey.text.trim().isEmpty) return;
    if (!_enabled) {
      setState(() => _enabled = true);
    }
    if (_models.isEmpty) {
      await _fetchModels(silentIfIncomplete: true);
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadFailed = false;
      _error = null;
    });
    try {
      final settings = await ref.read(modelSettingsStoreProvider).load();
      if (!mounted) return;
      final vendor = ModelVendors.match(vendorId: settings.vendorId, baseUrl: settings.baseUrl);
      final policy = ref.read(modelEndpointPolicyProvider);
      final baseUrl = settings.baseUrl.isEmpty ? policy.defaultBaseUrl(vendor) : settings.baseUrl;
      final cached = await ref.read(modelCatalogCacheProvider).load(
            vendorId: vendor.id,
            baseUrl: baseUrl,
          );
      if (!mounted) return;
      setState(() {
        _enabled = settings.enabled;
        _vendorId = vendor.id;
        _baseUrl.text = baseUrl;
        _apiKey.text = settings.apiKey;
        _selectedModel = settings.model;
        _models = cached;
        _loading = false;
      });
      if (cached.isEmpty) {
        await _fetchModels(silentIfIncomplete: true);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadFailed = true;
        _error = '$error';
      });
    }
  }

  Future<void> _selectVendor(ModelVendor vendor) async {
    if (vendor.id == _vendorId) return;
    final policy = ref.read(modelEndpointPolicyProvider);
    final baseUrl = vendor.id == ModelVendors.customId
        ? _baseUrl.text
        : policy.defaultBaseUrl(vendor);
    final cached = await ref.read(modelCatalogCacheProvider).load(
          vendorId: vendor.id,
          baseUrl: baseUrl,
        );
    if (!mounted) return;
    setState(() {
      _vendorId = vendor.id;
      if (vendor.id != ModelVendors.customId) {
        _baseUrl.text = policy.defaultBaseUrl(vendor);
      }
      _models = cached;
      _selectedModel = cached.contains(_selectedModel) ? _selectedModel : '';
      _error = null;
    });
    if (cached.isEmpty) {
      await _fetchModels(silentIfIncomplete: true);
    } else if (_selectedModel.trim().isEmpty) {
      setState(() => _selectedModel = cached.first);
    }
  }

  Future<bool> _fetchModels({
    bool silentIfIncomplete = false,
  }) async {
    if (_fetching) return _models.isNotEmpty;
    final endpointError = ref.read(modelEndpointPolicyProvider).validate(_baseUrl.text);
    if (endpointError != null) {
      if (!silentIfIncomplete) {
        setState(() => _error = endpointError);
      }
      return false;
    }
    if (_vendor.apiKeyRequired && _apiKey.text.trim().isEmpty) {
      if (!silentIfIncomplete) {
        setState(() => _error = '请先填写 API Key，再获取模型');
      }
      return false;
    }
    setState(() {
      _fetching = true;
      _error = null;
    });
    final vendorId = _vendorId;
    final baseUrl = _baseUrl.text.trim();
    final result = await ref.read(modelCatalogProvider).listModels(
          baseUrl: baseUrl,
          apiKey: _apiKey.text.trim(),
        );
    if (!mounted) return false;
    if (result.isFailure) {
      setState(() {
        _fetching = false;
        _error = result.failure.message;
      });
      return false;
    }
    final models = result.requireValue;
    await ref.read(modelCatalogCacheProvider).save(
          vendorId: vendorId,
          baseUrl: baseUrl,
          models: models,
        );
    if (!mounted) return false;
    setState(() {
      _models = models;
      _fetching = false;
      if (models.isEmpty) {
        _error = '没有获取到可用模型';
      } else if (_selectedModel.trim().isEmpty || !models.contains(_selectedModel)) {
        _selectedModel = models.first;
      }
    });
    return models.isNotEmpty;
  }

  Future<void> _pickModel() async {
    if (_models.isEmpty) {
      final fetched = await _fetchModels();
      if (!fetched || !mounted) return;
    }
    final picked = await showAppBottomSheet<String>(
      context: context,
      builder: (context) => _ModelPickerSheet(
        models: _models,
        selected: _selectedModel,
      ),
    );
    if (picked == null || !mounted) return;
    setState(() => _selectedModel = picked);
  }

  Future<void> _pasteApiKey() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty) {
      if (!mounted) return;
      showAppToast(context, '剪贴板里没有可粘贴的内容', tone: AppToastTone.info);
      return;
    }
    _apiKey.text = text;
    setState(() {
      _enabled = true;
      _error = null;
    });
    await _fetchModels();
  }

  Future<void> _clearCache() async {
    if (_clearing || _fetching) return;
    final confirmed = await showAppConfirmDialog(
      context: context,
      title: '清除模型缓存',
      message: '会删除本机保存的模型列表。当前已选模型和 API Key 会保留，下次切换模型时会重新获取。',
      confirmLabel: '清除',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _clearing = true);
    try {
      await ref.read(modelCatalogCacheProvider).clear();
      await AppLog.info('model', '已清除模型缓存');
      if (!mounted) return;
      setState(() {
        _models = const [];
        _clearing = false;
        _error = null;
      });
      showAppToast(context, '模型缓存已清除', tone: AppToastTone.success);
    } catch (error, stack) {
      await AppLog.error('model', '清除模型缓存失败', error: error, stackTrace: stack);
      if (!mounted) return;
      setState(() {
        _clearing = false;
        _error = '清除模型缓存失败';
      });
    }
  }

  Future<void> _openMore() async {
    final action = await showAppActionSheet<String>(
      context: context,
      title: '模型识别',
      items: const [
        AppActionSheetItem(value: 'refresh', label: '重新获取模型', icon: Icons.refresh_rounded),
        AppActionSheetItem(
          value: 'clear',
          label: '清除模型缓存',
          icon: Icons.delete_outline_rounded,
          destructive: true,
        ),
      ],
    );
    if (action == 'refresh') {
      await _fetchModels();
    } else if (action == 'clear') {
      await _clearCache();
    }
  }

  Future<void> _save() async {
    if (_busy) return;
    if (_enabled) {
      final endpointError = ref.read(modelEndpointPolicyProvider).validate(_baseUrl.text);
      if (endpointError != null) {
        setState(() => _error = endpointError);
        return;
      }
      if (_vendor.apiKeyRequired && _apiKey.text.trim().isEmpty) {
        setState(() => _error = '开启模型识别前，请先填写 API Key');
        return;
      }
      if (_selectedModel.trim().isEmpty || _models.isEmpty) {
        final fetched = await _fetchModels();
        if (!fetched || !mounted) return;
      }
    }
    final settings = ModelSettings(
      enabled: _enabled,
      baseUrl: _baseUrl.text.trim(),
      apiKey: _apiKey.text.trim(),
      model: _selectedModel.trim(),
      vendorId: _vendorId,
    );
    if (_enabled && !settings.isReady) {
      setState(() => _error = '开启模型识别前，请先填写 API Key 并选择模型');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(modelSettingsStoreProvider).save(settings);
      await AppLog.info('model', settings.enabled ? '已保存模型配置 ${settings.model}' : '已关闭模型识别');
      ref.read(ledgerTickProvider.notifier).bump();
      if (!mounted) return;
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      } else {
        setState(() => _saving = false);
        showAppToast(
          context,
          settings.enabled ? '已开启模型识别' : '已保存模型配置',
          tone: AppToastTone.success,
        );
      }
    } catch (error, stack) {
      await AppLog.error('model', '保存模型配置失败', error: error, stackTrace: stack);
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = '$error';
      });
    }
  }

  Future<void> _toggleEnabled(bool value) async {
    setState(() {
      _enabled = value;
      _error = null;
    });
    if (value && _models.isEmpty) {
      await _fetchModels(silentIfIncomplete: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.canvas,
      appBar: AppBar(
        title: const Text('模型识别'),
        actions: [
          if (!_loading && !_loadFailed)
            IconButton(
              tooltip: '更多',
              onPressed: _busy ? null : _openMore,
              icon: const Icon(Icons.more_horiz_rounded),
            ),
        ],
      ),
      body: _loading
          ? const FormPageSkeleton()
          : _loadFailed
              ? AppError(message: _error ?? '设置加载失败', onRetry: _load)
              : Column(
                  children: [
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                        children: [
                          Text(
                            _enabled && _selectedModel.trim().isNotEmpty
                                ? '当前：${_vendor.name} · $_selectedModel'
                                : '选好厂商，粘贴 API Key，保存后即可识别。模型会自动获取。',
                            style: const TextStyle(color: AppTheme.secondary, height: 1.45),
                          ),
                          const SizedBox(height: 20),
                          Container(
                            padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
                            decoration: BoxDecoration(
                              color: AppTheme.surface,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('使用模型识别', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                              subtitle: const Text('开启后，截图会发送到你选择的接口'),
                              value: _enabled,
                              activeThumbColor: Colors.white,
                              activeTrackColor: AppTheme.primary,
                              onChanged: _busy ? null : _toggleEnabled,
                            ),
                          ),
                          const SizedBox(height: 18),
                          const Text('厂商', style: TextStyle(color: AppTheme.secondary, letterSpacing: 1.1)),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: ModelVendors.all.map((vendor) {
                              final selected = vendor.id == _vendorId;
                              return ChoiceChip(
                                label: Text(vendor.name),
                                selected: selected,
                                showCheckmark: false,
                                onSelected: _busy ? null : (_) => _selectVendor(vendor),
                                labelStyle: TextStyle(
                                  color: selected ? Colors.white : AppTheme.ink,
                                  fontWeight: FontWeight.w600,
                                ),
                              );
                            }).toList(),
                          ),
                          if (_vendorId == 'ollama') ...[
                            const SizedBox(height: 10),
                            Text(
                              ref.read(platformCapabilitiesProvider).ollamaAddressHint,
                              style: const TextStyle(color: AppTheme.secondary, height: 1.4),
                            ),
                          ],
                          if (_vendorId == 'zhipu' || _vendorId == 'zhipu_coding') ...[
                            const SizedBox(height: 10),
                            Text(
                              _vendorId == 'zhipu_coding'
                                  ? '编程套餐额度走 Coding 接口。标准按量接口不会扣这份额度。'
                                  : '若额度在 GLM Coding Plan，请改选「智谱 Coding」。按量接口会提示余额不足。',
                              style: const TextStyle(color: AppTheme.secondary, height: 1.4),
                            ),
                          ],
                          const SizedBox(height: 16),
                          if (_showEndpointField)
                            TextField(
                              controller: _baseUrl,
                              keyboardType: TextInputType.url,
                              decoration: const InputDecoration(
                                labelText: '接口地址',
                                hintText: 'https://api.openai.com/v1',
                              ),
                            )
                          else
                            Text(
                              '接口：${_baseUrl.text}',
                              style: const TextStyle(color: AppTheme.secondary, height: 1.4),
                            ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _apiKey,
                            focusNode: _apiKeyFocus,
                            obscureText: _obscureKey,
                            textInputAction: TextInputAction.done,
                            onChanged: (value) {
                              if (value.trim().isNotEmpty && !_enabled) {
                                setState(() => _enabled = true);
                              }
                            },
                            onEditingComplete: () {
                              _apiKeyFocus.unfocus();
                            },
                            decoration: InputDecoration(
                              labelText: 'API Key',
                              hintText: _vendor.apiKeyRequired ? '粘贴后会自动获取模型' : '本地模型可以不填',
                              suffixIcon: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: '粘贴',
                                    onPressed: _busy ? null : _pasteApiKey,
                                    icon: const Icon(Icons.content_paste_rounded),
                                  ),
                                  IconButton(
                                    tooltip: _obscureKey ? '显示' : '隐藏',
                                    onPressed: () => setState(() => _obscureKey = !_obscureKey),
                                    icon: Icon(
                                      _obscureKey ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              const Text('模型', style: TextStyle(color: AppTheme.secondary, letterSpacing: 1.1)),
                              const Spacer(),
                              TextButton(
                                onPressed: _busy ? null : () => _fetchModels(),
                                child: Text(_fetching ? '正在获取' : '获取模型'),
                              ),
                            ],
                          ),
                          _ModelDropdown(
                            value: _selectedModel,
                            enabled: !_fetching,
                            onTap: _fetching ? () {} : _pickModel,
                          ),
                        ],
                      ),
                    ),
                    SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_error != null) ...[
                              Align(
                                alignment: Alignment.centerLeft,
                                child: Text(_error!, style: const TextStyle(color: AppTheme.clay)),
                              ),
                              const SizedBox(height: 8),
                            ],
                            AppButton(
                              label: _enabled ? '保存并开启' : '保存',
                              filled: true,
                              expand: true,
                              loading: _saving || _fetching,
                              onPressed: _busy ? null : _save,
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

class _ModelDropdown extends StatelessWidget {
  const _ModelDropdown({
    required this.value,
    required this.enabled,
    required this.onTap,
  });

  final String value;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hasValue = value.trim().isNotEmpty;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: InputDecorator(
        decoration: const InputDecoration(
          labelText: '已选模型',
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                hasValue ? value : (enabled ? '保存时会自动选择' : '正在获取模型'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  color: hasValue ? AppTheme.ink : AppTheme.muted,
                  fontWeight: hasValue ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
            Icon(
              Icons.expand_more_rounded,
              color: enabled ? AppTheme.secondary : AppTheme.muted,
            ),
          ],
        ),
      ),
    );
  }
}

class _ModelPickerSheet extends StatefulWidget {
  const _ModelPickerSheet({
    required this.models,
    required this.selected,
  });

  final List<String> models;
  final String selected;

  @override
  State<_ModelPickerSheet> createState() => _ModelPickerSheetState();
}

class _ModelPickerSheetState extends State<_ModelPickerSheet> {
  final _filter = TextEditingController();

  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppOverlayColors.of(context);
    final keyword = _filter.text.trim().toLowerCase();
    final visible = keyword.isEmpty
        ? widget.models
        : widget.models.where((item) => item.toLowerCase().contains(keyword)).toList();

    return AppSheetScaffold(
      title: '选择模型',
      scrollable: true,
      footer: SizedBox(
        width: double.infinity,
        child: AppOverlayButton(
          label: '取消',
          onPressed: () => Navigator.pop(context),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _filter,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: '筛选模型',
              hintText: '输入名称过滤',
            ),
          ),
          const SizedBox(height: 8),
          if (visible.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text('没有匹配的模型', style: TextStyle(color: colors.muted)),
            )
          else
            for (var i = 0; i < visible.length; i++) ...[
              if (i > 0) Divider(height: 1, color: colors.line),
              InkWell(
                onTap: () => Navigator.pop(context, visible[i]),
                child: SizedBox(
                  height: 52,
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          visible[i],
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: colors.ink),
                        ),
                      ),
                      if (visible[i] == widget.selected)
                        Icon(Icons.check_rounded, size: 20, color: colors.primary),
                    ],
                  ),
                ),
              ),
            ],
        ],
      ),
    );
  }
}
