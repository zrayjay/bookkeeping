import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/di/providers.dart';
import '../../core/logging/app_log.dart';
import '../../app/theme/app_overlay_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/widgets/app_overlays.dart';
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
  bool _enabled = false;
  bool _loading = true;
  bool _saving = false;
  bool _fetching = false;
  bool _loadFailed = false;
  String _vendorId = ModelVendors.all.first.id;
  String _selectedModel = '';
  String? _error;
  List<String> _models = const [];

  ModelVendor get _vendor => ModelVendors.byId(_vendorId);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _baseUrl.dispose();
    _apiKey.dispose();
    super.dispose();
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
      setState(() {
        _enabled = settings.enabled;
        _vendorId = vendor.id;
        _baseUrl.text = settings.baseUrl.isEmpty ? vendor.baseUrl : settings.baseUrl;
        _apiKey.text = settings.apiKey;
        _selectedModel = settings.model;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadFailed = true;
        _error = '$error';
      });
    }
  }

  void _selectVendor(ModelVendor vendor) {
    if (vendor.id == _vendorId) return;
    setState(() {
      _vendorId = vendor.id;
      if (vendor.id != ModelVendors.customId) {
        _baseUrl.text = vendor.baseUrl;
      }
      _models = const [];
      _selectedModel = '';
      _error = null;
    });
  }

  Future<void> _fetchModels() async {
    if (_baseUrl.text.trim().isEmpty) {
      setState(() => _error = '请先选择厂商或填写接口地址');
      return;
    }
    if (_vendor.apiKeyRequired && _apiKey.text.trim().isEmpty) {
      setState(() => _error = '请先填写 API Key，再获取模型');
      return;
    }
    setState(() {
      _fetching = true;
      _error = null;
    });
    final result = await ref.read(modelCatalogProvider).listModels(
          baseUrl: _baseUrl.text.trim(),
          apiKey: _apiKey.text.trim(),
        );
    if (!mounted) return;
    result.fold(
      (models) {
        setState(() {
          _models = models;
          _fetching = false;
          _selectedModel = models.isEmpty ? '' : models.first;
          if (models.isEmpty) {
            _error = '没有获取到可用模型';
          }
        });
      },
      (failure) {
        setState(() {
          _fetching = false;
          _error = failure.message;
        });
      },
    );
  }

  Future<void> _pickModel() async {
    if (_models.isEmpty) {
      setState(() => _error = '请先获取模型列表');
      return;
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

  Future<void> _save() async {
    final settings = ModelSettings(
      enabled: _enabled,
      baseUrl: _baseUrl.text.trim(),
      apiKey: _apiKey.text.trim(),
      model: _selectedModel.trim(),
      vendorId: _vendorId,
    );
    if (_enabled && settings.apiKeyRequired && settings.apiKey.trim().isEmpty) {
      setState(() => _error = '开启模型识别前，请先填写 API Key');
      return;
    }
    if (_enabled && !settings.isReady) {
      setState(() => _error = '开启模型识别前，请先获取并选择模型');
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
      Navigator.of(context).pop();
    } catch (error, stack) {
      await AppLog.error('model', '保存模型配置失败', error: error, stackTrace: stack);
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = '$error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.canvas,
      appBar: AppBar(title: const Text('模型识别')),
      body: _loading
          ? const FormPageSkeleton()
          : _loadFailed
              ? AppError(message: _error ?? '设置加载失败', onRetry: _load)
              : ListView(
                  padding: EdgeInsets.fromLTRB(24, 8, 24, 24 + MediaQuery.paddingOf(context).bottom),
                  children: [
                    const Text(
                      '先选厂商，填好 API Key 后获取模型列表，再选一个用来识别截图。',
                      style: TextStyle(color: AppTheme.secondary, height: 1.45),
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
                        onChanged: (value) => setState(() => _enabled = value),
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
                          onSelected: (_) => _selectVendor(vendor),
                          labelStyle: TextStyle(
                            color: selected ? Colors.white : AppTheme.ink,
                            fontWeight: FontWeight.w600,
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _baseUrl,
                      keyboardType: TextInputType.url,
                      decoration: const InputDecoration(
                        labelText: '接口地址',
                        hintText: 'https://api.openai.com/v1',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _apiKey,
                      obscureText: true,
                      decoration: InputDecoration(
                        labelText: 'API Key',
                        hintText: _vendor.apiKeyRequired ? '填写后再获取模型' : '本地模型可以不填',
                      ),
                    ),
                    const SizedBox(height: 16),
                    AppButton(
                      label: '获取模型',
                      outlined: true,
                      expand: true,
                      loading: _fetching,
                      onPressed: _fetching ? null : _fetchModels,
                    ),
                    const SizedBox(height: 16),
                    _ModelDropdown(
                      value: _selectedModel,
                      enabled: _models.isNotEmpty,
                      onTap: _pickModel,
                    ),
                    SizedBox(
                      height: 36,
                      child: _error == null
                          ? null
                          : Align(
                              alignment: Alignment.centerLeft,
                              child: Text(_error!, style: const TextStyle(color: AppTheme.clay)),
                            ),
                    ),
                    const SizedBox(height: 12),
                    AppButton(
                      label: '保存',
                      filled: true,
                      expand: true,
                      loading: _saving,
                      onPressed: _saving ? null : _save,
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
          labelText: '模型',
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                hasValue ? value : (enabled ? '请选择模型' : '获取模型后可选择'),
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
