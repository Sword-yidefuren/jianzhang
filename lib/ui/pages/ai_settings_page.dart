import 'package:flutter/material.dart';

import '../../domain/ai_client.dart';
import '../../domain/ai_config.dart';
import '../../state/ledger_controller.dart';
import '../theme.dart';
import '../widgets/components.dart';

class AiSettingsPage extends StatefulWidget {
  const AiSettingsPage({
    super.key,
    required this.controller,
    this.transport,
  });

  final LedgerController controller;
  final AiChatTransport? transport;

  @override
  State<AiSettingsPage> createState() => _AiSettingsPageState();
}

class _AiSettingsPageState extends State<AiSettingsPage> {
  late bool _enabled;
  late String _providerId;
  late bool _redactDetails;
  late final TextEditingController _apiKeyCtrl;
  late final TextEditingController _baseUrlCtrl;
  late final TextEditingController _modelCtrl;
  late final TextEditingController _visionModelCtrl;

  bool _obscureKey = true;
  bool _testing = false;
  String? _statusMessage;
  bool _statusIsError = false;
  String? _baseUrlError;
  String? _modelError;

  @override
  void initState() {
    super.initState();
    final cfg = widget.controller.aiConfig;
    _enabled = cfg.enabled;
    _providerId = cfg.providerId;
    _redactDetails = cfg.redactDetails;
    _apiKeyCtrl = TextEditingController(text: cfg.apiKey);
    _baseUrlCtrl = TextEditingController(text: cfg.baseUrl);
    _modelCtrl = TextEditingController(text: cfg.model);
    _visionModelCtrl = TextEditingController(text: cfg.visionModel);
  }

  @override
  void dispose() {
    _apiKeyCtrl.dispose();
    _baseUrlCtrl.dispose();
    _modelCtrl.dispose();
    _visionModelCtrl.dispose();
    super.dispose();
  }

  AiAssistantConfig _buildDraftConfig() {
    return AiAssistantConfig(
      enabled: _enabled,
      providerId: _providerId,
      baseUrl: _baseUrlCtrl.text.trim(),
      model: _modelCtrl.text.trim(),
      visionModel: _visionModelCtrl.text.trim(),
      redactDetails: _redactDetails,
      apiKey: _apiKeyCtrl.text.trim(),
    );
  }

  void _selectPreset(AiProviderPreset preset) {
    setState(() {
      _providerId = preset.id;
      if (preset.id != 'custom') {
        _baseUrlCtrl.text = preset.defaultBaseUrl;
        _modelCtrl.text = preset.defaultModel;
      }
      _baseUrlError = null;
      _modelError = null;
      _statusMessage = null;
    });
  }

  bool _validateFields({required bool requireKey}) {
    final baseUrl = _baseUrlCtrl.text.trim();
    final model = _modelCtrl.text.trim();
    final apiKey = _apiKeyCtrl.text.trim();
    String? urlErr;
    String? modelErr;

    if (_enabled || requireKey) {
      if (baseUrl.isEmpty) {
        urlErr = '请填写接口地址';
      } else {
        try {
          _buildDraftConfig().resolveChatCompletionsUri();
        } on FormatException catch (e) {
          urlErr = e.message;
        }
      }
      if (model.isEmpty) {
        modelErr = '请填写主模型名称';
      }
    }

    setState(() {
      _baseUrlError = urlErr;
      _modelError = modelErr;
    });

    if (urlErr != null || modelErr != null) return false;
    if (requireKey && apiKey.isEmpty) {
      setState(() {
        _statusMessage = '请先填写 API Key 再测试连接。';
        _statusIsError = true;
      });
      return false;
    }
    return true;
  }

  Future<void> _testConnection() async {
    if (_testing) return;
    if (!_validateFields(requireKey: true)) return;
    setState(() {
      _testing = true;
      _statusMessage = null;
    });
    try {
      final res = await testAiConnection(
        _buildDraftConfig().copyWith(enabled: true),
        transport: widget.transport,
      );
      if (!mounted) return;
      setState(() {
        _statusMessage =
            '连接成功（${res.modelUsed} · ${res.latencyMs} ms）';
        _statusIsError = false;
      });
    } on AiClientException catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage = e.message;
        _statusIsError = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage = '连接测试失败：$e';
        _statusIsError = true;
      });
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  void _save() {
    if (!_validateFields(requireKey: false)) return;
    final draft = _buildDraftConfig();
    if (draft.enabled && draft.apiKey.isEmpty) {
      setState(() {
        _statusMessage = '请先填写 API Key，或先关闭「启用 AI 小助手」。';
        _statusIsError = true;
      });
      return;
    }
    widget.controller.saveAiConfig(draft);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          draft.isConfigured
              ? 'AI 小助手已开启（${draft.providerLabel}）'
              : '已保存 AI 小助手配置',
        ),
      ),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    MediaQuery.platformBrightnessOf(context);
    final preset = aiPresetById(_providerId);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.paper,
        surfaceTintColor: Colors.transparent,
        title: Text(
          'AI 小助手设置',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: AppColors.ink,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          SectionCard(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '启用 AI 小助手',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '未配置或断网时自动退回本机规则；所有写/改/删操作仍需你点确认。',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.muted,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Switch(
                  key: const Key('ai-enabled-switch'),
                  value: _enabled,
                  onChanged: (value) => setState(() {
                    _enabled = value;
                    _statusMessage = null;
                  }),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SectionCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '服务商预设',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final item in aiProviderPresets)
                      ChoiceChip(
                        key: Key('ai-preset-${item.id}'),
                        label: Text(
                          item.name,
                          style: const TextStyle(fontSize: 12.5),
                        ),
                        selected: _providerId == item.id,
                        onSelected: (_) => _selectPreset(item),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  preset.hint,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.muted,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  key: const Key('ai-apikey-input'),
                  controller: _apiKeyCtrl,
                  obscureText: _obscureKey,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    labelText: 'API Key',
                    hintText: 'sk-...',
                    helperText: '仅保存在本机隔离文件，导出 .sqlite 备份不会包含密钥',
                    helperMaxLines: 2,
                    suffixIcon: IconButton(
                      tooltip: _obscureKey ? '显示密钥' : '隐藏密钥',
                      onPressed: () =>
                          setState(() => _obscureKey = !_obscureKey),
                      icon: Icon(
                        _obscureKey
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 19,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  key: const Key('ai-baseurl-input'),
                  controller: _baseUrlCtrl,
                  autocorrect: false,
                  keyboardType: TextInputType.url,
                  onChanged: (_) {
                    if (_baseUrlError != null) {
                      setState(() => _baseUrlError = null);
                    }
                  },
                  decoration: InputDecoration(
                    labelText: '接口地址（Base URL）',
                    hintText: 'https://api.deepseek.com/v1',
                    errorText: _baseUrlError,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  key: const Key('ai-model-input'),
                  controller: _modelCtrl,
                  autocorrect: false,
                  onChanged: (_) {
                    if (_modelError != null) {
                      setState(() => _modelError = null);
                    }
                  },
                  decoration: InputDecoration(
                    labelText: '主模型',
                    hintText: 'deepseek-flash',
                    errorText: _modelError,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  key: const Key('ai-vision-model-input'),
                  controller: _visionModelCtrl,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: '识图模型（可选）',
                    hintText: '留空则复用主模型',
                    helperText: '如主模型不支持识图，可单独填视觉模型名（如 qwen-vl-max、gemini-2.5-flash）',
                    helperMaxLines: 2,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SectionCard(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '脱敏模式',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '发给模型时不传具体商家名与备注，仅传日期、分类、账户与金额。',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.muted,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Switch(
                  key: const Key('ai-redact-switch'),
                  value: _redactDetails,
                  onChanged: (value) => setState(() => _redactDetails = value),
                ),
              ],
            ),
          ),
          if (_statusMessage != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: _statusIsError
                    ? AppColors.expenseSoft
                    : AppColors.incomeSoft,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: _statusIsError
                      ? AppColors.expense.withValues(alpha: 0.3)
                      : AppColors.income.withValues(alpha: 0.3),
                ),
              ),
              child: Text(
                _statusMessage!,
                key: const Key('ai-test-status'),
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.45,
                  color: _statusIsError ? AppColors.expense : AppColors.income,
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  key: const Key('ai-test-btn'),
                  onPressed: _testing ? null : _testConnection,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 46),
                  ),
                  child: _testing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('测试连接'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  key: const Key('ai-save-btn'),
                  onPressed: _testing ? null : _save,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 46),
                  ),
                  child: const Text('保存配置'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
