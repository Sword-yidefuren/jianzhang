import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

class AiProviderPreset {
  const AiProviderPreset({
    required this.id,
    required this.name,
    required this.defaultBaseUrl,
    required this.defaultModel,
    required this.hint,
    required this.supportsVisionByDefault,
  });

  final String id;
  final String name;
  final String defaultBaseUrl;
  final String defaultModel;
  final String hint;
  final bool supportsVisionByDefault;
}

const aiProviderPresets = <AiProviderPreset>[
  AiProviderPreset(
    id: 'deepseek',
    name: 'DeepSeek',
    defaultBaseUrl: 'https://api.deepseek.com/v1',
    defaultModel: 'deepseek-flash',
    hint: 'DeepSeek 官方接口（deepseek-flash 即 V4.1-Flash，原生支持识图与工具调用）',
    supportsVisionByDefault: true,
  ),
  AiProviderPreset(
    id: 'gemini',
    name: 'Gemini',
    defaultBaseUrl: 'https://generativelanguage.googleapis.com/v1beta/openai',
    defaultModel: 'gemini-2.5-flash',
    hint: 'OpenAI 兼容端点，原生支持识图与工具调用',
    supportsVisionByDefault: true,
  ),
  AiProviderPreset(
    id: 'qwen',
    name: '通义千问',
    defaultBaseUrl: 'https://dashscope.aliyuncs.com/compatible-mode/v1',
    defaultModel: 'qwen-plus',
    hint: '阿里云百炼兼容接口；识图可在下方填 qwen-vl-max',
    supportsVisionByDefault: false,
  ),
  AiProviderPreset(
    id: 'openai',
    name: 'OpenAI',
    defaultBaseUrl: 'https://api.openai.com/v1',
    defaultModel: 'gpt-4o-mini',
    hint: 'OpenAI 官方接口，支持识图与工具调用',
    supportsVisionByDefault: true,
  ),
  AiProviderPreset(
    id: 'custom',
    name: '自定义',
    defaultBaseUrl: '',
    defaultModel: '',
    hint: '支持任意 OpenAI 兼容接口（中转站、硅基流动、OpenRouter、本地 Ollama 等）',
    supportsVisionByDefault: false,
  ),
];

AiProviderPreset aiPresetById(String id) {
  return aiProviderPresets.firstWhere(
    (preset) => preset.id == id,
    orElse: () => aiProviderPresets.last,
  );
}

class AiAssistantConfig {
  const AiAssistantConfig({
    this.enabled = false,
    this.providerId = 'deepseek',
    this.baseUrl = 'https://api.deepseek.com/v1',
    this.model = 'deepseek-flash',
    this.visionModel = '',
    this.redactDetails = false,
    this.apiKey = '',
  });

  final bool enabled;
  final String providerId;
  final String baseUrl;
  final String model;
  final String visionModel;
  final bool redactDetails;
  final String apiKey;

  bool get isConfigured =>
      enabled &&
      apiKey.trim().isNotEmpty &&
      baseUrl.trim().isNotEmpty &&
      model.trim().isNotEmpty;

  String get effectiveVisionModel =>
      visionModel.trim().isNotEmpty ? visionModel.trim() : model.trim();

  String get providerLabel => aiPresetById(providerId).name;

  Uri resolveChatCompletionsUri() {
    var raw = baseUrl.trim();
    if (raw.isEmpty) {
      throw const FormatException('接口地址不能为空');
    }
    while (raw.endsWith('/')) {
      raw = raw.substring(0, raw.length - 1);
    }
    if (!raw.endsWith('/chat/completions')) {
      raw = '$raw/chat/completions';
    }
    final uri = Uri.tryParse(raw);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      throw const FormatException('接口地址格式不正确，请以 http:// 或 https:// 开头');
    }
    return uri;
  }

  AiAssistantConfig copyWith({
    bool? enabled,
    String? providerId,
    String? baseUrl,
    String? model,
    String? visionModel,
    bool? redactDetails,
    String? apiKey,
  }) {
    return AiAssistantConfig(
      enabled: enabled ?? this.enabled,
      providerId: providerId ?? this.providerId,
      baseUrl: baseUrl ?? this.baseUrl,
      model: model ?? this.model,
      visionModel: visionModel ?? this.visionModel,
      redactDetails: redactDetails ?? this.redactDetails,
      apiKey: apiKey ?? this.apiKey,
    );
  }
}

/// 独立于 SQLite 的本机密钥存储，确保 `VACUUM INTO` `.sqlite` 备份永不包含 API Key。
class AiCredentialStore {
  AiCredentialStore._({this._file});

  factory AiCredentialStore.forDatabasePath(String databasePath) {
    if (databasePath == ':memory:') {
      return AiCredentialStore._();
    }
    final dir = p.dirname(databasePath);
    return AiCredentialStore._(file: File(p.join(dir, '.ai_credentials.json')));
  }

  final File? _file;
  String _memoryKey = '';

  String readApiKey() {
    final file = _file;
    if (file == null) return _memoryKey;
    try {
      if (!file.existsSync()) return '';
      final raw = file.readAsStringSync();
      if (raw.trim().isEmpty) return '';
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final key = decoded['apiKey'];
        if (key is String) return key.trim();
      }
      return '';
    } catch (_) {
      return '';
    }
  }

  void writeApiKey(String apiKey) {
    final trimmed = apiKey.trim();
    final file = _file;
    if (file == null) {
      _memoryKey = trimmed;
      return;
    }
    try {
      if (trimmed.isEmpty) {
        if (file.existsSync()) file.deleteSync();
        return;
      }
      if (!file.parent.existsSync()) {
        file.parent.createSync(recursive: true);
      }
      final tmpFile = File('${file.path}.tmp');
      tmpFile.writeAsStringSync(
        jsonEncode(<String, String>{'apiKey': trimmed}),
        flush: true,
      );
      if (file.existsSync()) {
        file.deleteSync();
      }
      tmpFile.renameSync(file.path);
    } catch (_) {
      // 安全降级：写入异常时不崩溃应用主流程
    }
  }
}
