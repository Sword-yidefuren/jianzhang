import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'ai_config.dart';

enum AiErrorKind {
  invalidConfig,
  authFailed,
  insufficientBalance,
  rateLimited,
  visionUnsupported,
  toolsUnsupported,
  timeout,
  network,
  serverError,
  invalidResponse,
  cancelled,
}

class AiClientException implements Exception {
  const AiClientException({
    required this.kind,
    required this.message,
    this.detail = '',
    this.statusCode,
  });

  final AiErrorKind kind;
  final String message;
  final String detail;
  final int? statusCode;

  @override
  String toString() => 'AiClientException($kind, $statusCode): $message';
}

class AiToolCall {
  const AiToolCall({
    required this.id,
    required this.name,
    required this.argumentsJson,
  });

  final String id;
  final String name;
  final String argumentsJson;

  Map<String, dynamic> toOpenAiMap() => {
    'id': id,
    'type': 'function',
    'function': {'name': name, 'arguments': argumentsJson},
  };
}

class AiCompletionResponse {
  const AiCompletionResponse({
    required this.content,
    this.toolCalls = const [],
    this.finishReason,
    this.reasoningContent,
  });

  final String content;
  final List<AiToolCall> toolCalls;
  final String? finishReason;
  final String? reasoningContent;
}

class AiCancelToken {
  bool _cancelled = false;
  final List<void Function()> _listeners = [];

  bool get isCancelled => _cancelled;

  void onCancel(void Function() listener) {
    if (_cancelled) {
      listener();
      return;
    }
    _listeners.add(listener);
  }

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    final copy = List<void Function()>.of(_listeners);
    _listeners.clear();
    for (final fn in copy) {
      fn();
    }
  }
}

abstract class AiChatTransport {
  Future<AiCompletionResponse> createChatCompletion({
    required AiAssistantConfig config,
    required List<Map<String, dynamic>> messages,
    List<Map<String, dynamic>>? tools,
    String? modelOverride,
    Duration timeout = const Duration(seconds: 45),
    AiCancelToken? cancelToken,
  });
}

abstract class AiStreamingChatTransport implements AiChatTransport {
  Future<AiCompletionResponse> streamChatCompletion({
    required AiAssistantConfig config,
    required List<Map<String, dynamic>> messages,
    List<Map<String, dynamic>>? tools,
    String? modelOverride,
    Duration timeout = const Duration(seconds: 45),
    Duration idleTimeout = const Duration(seconds: 60),
    AiCancelToken? cancelToken,
    void Function(String contentDelta)? onContent,
    void Function(String reasoningDelta)? onReasoning,
  });
}

class _SseToolCallBuilder {
  String id = '';
  String name = '';
  final StringBuffer arguments = StringBuffer();
}

/// OpenAI 兼容 SSE 流式响应累积器。
class AiSseAccumulator {
  AiSseAccumulator({this.onContent, this.onReasoning});

  final void Function(String contentDelta)? onContent;
  final void Function(String reasoningDelta)? onReasoning;

  final StringBuffer _content = StringBuffer();
  final StringBuffer _reasoning = StringBuffer();
  final Map<int, _SseToolCallBuilder> _toolCalls = {};
  String? _finishReason;
  bool _done = false;

  bool get done => _done;

  void addLine(String line) {
    final trimmed = line.trim();
    if (trimmed.isEmpty || trimmed.startsWith(':')) return;
    if (!trimmed.startsWith('data:')) return;
    final data = trimmed.substring(5).trim();
    if (data.isEmpty) return;
    if (data == '[DONE]') {
      _done = true;
      return;
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(data);
    } catch (_) {
      return;
    }
    if (decoded is! Map<String, dynamic>) return;
    final choices = decoded['choices'];
    if (choices is! List || choices.isEmpty) return;
    final first = choices.first;
    if (first is! Map<String, dynamic>) return;

    final finishReason = first['finish_reason'];
    if (finishReason is String && finishReason.isNotEmpty) {
      _finishReason = finishReason;
    }

    final delta = first['delta'];
    if (delta is! Map<String, dynamic>) return;

    final rawContent = delta['content'];
    if (rawContent is String && rawContent.isNotEmpty) {
      _content.write(rawContent);
      onContent?.call(rawContent);
    }

    final rawReasoning = delta['reasoning_content'];
    if (rawReasoning is String && rawReasoning.isNotEmpty) {
      _reasoning.write(rawReasoning);
      onReasoning?.call(rawReasoning);
    }

    final rawTools = delta['tool_calls'];
    if (rawTools is List) {
      for (final item in rawTools) {
        if (item is! Map<String, dynamic>) continue;
        final index = item['index'] is int ? item['index'] as int : 0;
        final builder = _toolCalls.putIfAbsent(index, _SseToolCallBuilder.new);
        final id = item['id'];
        if (id is String && id.isNotEmpty && builder.id.isEmpty) {
          builder.id = id;
        }
        final fn = item['function'];
        if (fn is Map<String, dynamic>) {
          final name = fn['name'];
          if (name is String && name.isNotEmpty && builder.name.isEmpty) {
            builder.name = name;
          }
          final args = fn['arguments'];
          if (args is String && args.isNotEmpty) {
            builder.arguments.write(args);
          }
        }
      }
    }
  }

  AiCompletionResponse build() {
    final sortedKeys = _toolCalls.keys.toList()..sort();
    final toolCalls = <AiToolCall>[];
    for (final index in sortedKeys) {
      final builder = _toolCalls[index]!;
      final name = builder.name.trim();
      if (name.isEmpty) continue;
      final id = builder.id.isNotEmpty ? builder.id : 'call_$index';
      final args = builder.arguments.toString();
      toolCalls.add(
        AiToolCall(
          id: id,
          name: name,
          argumentsJson: args.isEmpty ? '{}' : args,
        ),
      );
    }

    final reasoning = _reasoning.toString();
    return AiCompletionResponse(
      content: _content.toString().trim(),
      toolCalls: toolCalls,
      finishReason: _finishReason,
      reasoningContent: reasoning.isEmpty ? null : reasoning,
    );
  }
}

class HttpAiChatTransport implements AiStreamingChatTransport {
  const HttpAiChatTransport();

  static ({Uri uri, String apiKey, String model}) _prepareRequest({
    required AiAssistantConfig config,
    String? modelOverride,
    AiCancelToken? cancelToken,
  }) {
    if (cancelToken?.isCancelled ?? false) {
      throw const AiClientException(
        kind: AiErrorKind.cancelled,
        message: '已取消本次请求。',
      );
    }

    final apiKey = config.apiKey.trim();
    if (apiKey.isEmpty) {
      throw const AiClientException(
        kind: AiErrorKind.invalidConfig,
        message: '还没有填写 API Key，请先到「AI 小助手设置」里配置。',
      );
    }

    final model = (modelOverride ?? config.model).trim();
    if (model.isEmpty) {
      throw const AiClientException(
        kind: AiErrorKind.invalidConfig,
        message: '还没有填写模型名称，请先到「AI 小助手设置」里配置。',
      );
    }

    final Uri uri;
    try {
      uri = config.resolveChatCompletionsUri();
    } on FormatException catch (e) {
      throw AiClientException(
        kind: AiErrorKind.invalidConfig,
        message: e.message,
      );
    }
    return (uri: uri, apiKey: apiKey, model: model);
  }

  static Map<String, dynamic> _buildPayload({
    required String model,
    required List<Map<String, dynamic>> messages,
    List<Map<String, dynamic>>? tools,
    required bool stream,
  }) {
    final payload = <String, dynamic>{
      'model': model,
      'messages': messages,
      'temperature': 0.2,
      'max_tokens': 4096,
      if (stream) 'stream': true,
    };
    if (tools != null && tools.isNotEmpty) {
      payload['tools'] = tools;
      payload['tool_choice'] = 'auto';
    }
    return payload;
  }

  static Future<HttpClientResponse> _sendJsonRequest(
    HttpClient client,
    Uri uri,
    String apiKey,
    Map<String, dynamic> payload,
  ) async {
    final bodyBytes = utf8.encode(jsonEncode(payload));
    final request = await client.postUrl(uri);
    request.headers.set(
      HttpHeaders.contentTypeHeader,
      'application/json; charset=utf-8',
    );
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $apiKey');
    request.contentLength = bodyBytes.length;
    request.add(bodyBytes);
    return request.close();
  }

  static Never _rethrowMappedError(Object error, AiCancelToken? cancelToken) {
    if (cancelToken?.isCancelled ?? false) {
      throw const AiClientException(
        kind: AiErrorKind.cancelled,
        message: '已取消本次请求。',
      );
    }
    if (error is AiClientException) {
      throw error;
    }
    if (error is TimeoutException) {
      throw const AiClientException(
        kind: AiErrorKind.timeout,
        message: '请求超时了，请稍后重试，或点下方改用本机规则查询。',
      );
    }
    if (error is HandshakeException) {
      throw AiClientException(
        kind: AiErrorKind.network,
        message: '安全连接失败，请检查接口地址和网络环境。',
        detail: error.message,
      );
    }
    if (error is SocketException) {
      throw AiClientException(
        kind: AiErrorKind.network,
        message: '网络不可用或无法连接接口服务，可改用本机规则查询。',
        detail: error.message,
      );
    }
    if (error is HttpException) {
      throw AiClientException(
        kind: AiErrorKind.network,
        message: '网络请求中断，请稍后重试。',
        detail: error.message,
      );
    }
    if (error is FormatException) {
      throw AiClientException(
        kind: AiErrorKind.invalidResponse,
        message: '服务返回了无法解析的内容。',
        detail: error.message,
      );
    }
    throw AiClientException(
      kind: AiErrorKind.network,
      message: '网络请求中断，请稍后重试。',
      detail: error.toString(),
    );
  }

  @override
  Future<AiCompletionResponse> createChatCompletion({
    required AiAssistantConfig config,
    required List<Map<String, dynamic>> messages,
    List<Map<String, dynamic>>? tools,
    String? modelOverride,
    Duration timeout = const Duration(seconds: 45),
    AiCancelToken? cancelToken,
  }) async {
    final prepared = _prepareRequest(
      config: config,
      modelOverride: modelOverride,
      cancelToken: cancelToken,
    );
    final payload = _buildPayload(
      model: prepared.model,
      messages: messages,
      tools: tools,
      stream: false,
    );

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    cancelToken?.onCancel(() => client.close(force: true));

    try {
      final responseFuture = () async {
        final response = await _sendJsonRequest(
          client,
          prepared.uri,
          prepared.apiKey,
          payload,
        );
        final text = await response.transform(utf8.decoder).join();
        return (status: response.statusCode, body: text);
      }();

      final result = await responseFuture.timeout(timeout);
      if (cancelToken?.isCancelled ?? false) {
        throw const AiClientException(
          kind: AiErrorKind.cancelled,
          message: '已取消本次请求。',
        );
      }

      if (result.status < 200 || result.status >= 300) {
        throw _mapHttpError(result.status, result.body);
      }

      return _parseSuccessResponse(result.body);
    } on AiClientException {
      if (cancelToken?.isCancelled ?? false) {
        throw const AiClientException(
          kind: AiErrorKind.cancelled,
          message: '已取消本次请求。',
        );
      }
      rethrow;
    } on Object catch (e) {
      _rethrowMappedError(e, cancelToken);
    } finally {
      client.close(force: false);
    }
  }

  @override
  Future<AiCompletionResponse> streamChatCompletion({
    required AiAssistantConfig config,
    required List<Map<String, dynamic>> messages,
    List<Map<String, dynamic>>? tools,
    String? modelOverride,
    Duration timeout = const Duration(seconds: 45),
    Duration idleTimeout = const Duration(seconds: 60),
    AiCancelToken? cancelToken,
    void Function(String contentDelta)? onContent,
    void Function(String reasoningDelta)? onReasoning,
  }) async {
    final prepared = _prepareRequest(
      config: config,
      modelOverride: modelOverride,
      cancelToken: cancelToken,
    );
    final payload = _buildPayload(
      model: prepared.model,
      messages: messages,
      tools: tools,
      stream: true,
    );

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    cancelToken?.onCancel(() => client.close(force: true));

    try {
      final response = await _sendJsonRequest(
        client,
        prepared.uri,
        prepared.apiKey,
        payload,
      ).timeout(timeout);

      if (cancelToken?.isCancelled ?? false) {
        throw const AiClientException(
          kind: AiErrorKind.cancelled,
          message: '已取消本次请求。',
        );
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final body = await response.transform(utf8.decoder).join().timeout(timeout);
        throw _mapHttpError(response.statusCode, body);
      }

      final contentType =
          response.headers.value(HttpHeaders.contentTypeHeader)?.toLowerCase() ??
          '';
      if (!contentType.contains('text/event-stream')) {
        final body = await response.transform(utf8.decoder).join().timeout(timeout);
        final parsed = _parseSuccessResponse(body);
        if (parsed.reasoningContent != null &&
            parsed.reasoningContent!.isNotEmpty) {
          onReasoning?.call(parsed.reasoningContent!);
        }
        if (parsed.content.isNotEmpty) {
          onContent?.call(parsed.content);
        }
        return parsed;
      }

      final accumulator = AiSseAccumulator(
        onContent: onContent,
        onReasoning: onReasoning,
      );
      final lineStream = response
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .timeout(idleTimeout);

      await for (final line in lineStream) {
        if (cancelToken?.isCancelled ?? false) {
          throw const AiClientException(
            kind: AiErrorKind.cancelled,
            message: '已取消本次请求。',
          );
        }
        accumulator.addLine(line);
        if (accumulator.done) break;
      }

      if (cancelToken?.isCancelled ?? false) {
        throw const AiClientException(
          kind: AiErrorKind.cancelled,
          message: '已取消本次请求。',
        );
      }

      return accumulator.build();
    } on AiClientException {
      if (cancelToken?.isCancelled ?? false) {
        throw const AiClientException(
          kind: AiErrorKind.cancelled,
          message: '已取消本次请求。',
        );
      }
      rethrow;
    } on Object catch (e) {
      _rethrowMappedError(e, cancelToken);
    } finally {
      client.close(force: false);
    }
  }

  static AiClientException _mapHttpError(int statusCode, String body) {
    final lower = body.toLowerCase();
    final extracted = _extractErrorMessage(body);
    final detail = extracted.length > 180
        ? '${extracted.substring(0, 180)}…'
        : extracted;

    if (statusCode == 401 || statusCode == 403) {
      return AiClientException(
        kind: AiErrorKind.authFailed,
        statusCode: statusCode,
        detail: detail,
        message: 'API Key 无效或没有权限，请到「AI 小助手设置」核对后重试。',
      );
    }
    if (statusCode == 402 ||
        lower.contains('insufficient_balance') ||
        lower.contains('insufficient balance') ||
        lower.contains('quota') ||
        lower.contains('credit')) {
      return AiClientException(
        kind: AiErrorKind.insufficientBalance,
        statusCode: statusCode,
        detail: detail,
        message: '账户余额或额度不足，请充值后再试。',
      );
    }
    if (statusCode == 429) {
      return AiClientException(
        kind: AiErrorKind.rateLimited,
        statusCode: statusCode,
        detail: detail,
        message: '请求太频繁了，稍等几秒再试试。',
      );
    }
    if (statusCode == 400 || statusCode == 422) {
      if (lower.contains('image_url') ||
          lower.contains('vision') ||
          lower.contains('multimodal') ||
          lower.contains('unknown variant') ||
          lower.contains('expected a string') ||
          (lower.contains('image') && lower.contains('support'))) {
        return AiClientException(
          kind: AiErrorKind.visionUnsupported,
          statusCode: statusCode,
          detail: detail,
          message:
              '当前模型暂不支持识图。可以在「AI 小助手设置」里切换或单独填一个视觉模型，或者直接把支付文字复制发给我。',
        );
      }
      if (lower.contains('tool') || lower.contains('function')) {
        return AiClientException(
          kind: AiErrorKind.toolsUnsupported,
          statusCode: statusCode,
          detail: detail,
          message: '当前模型不支持账本工具调用，请换成支持 Function Calling 的模型。',
        );
      }
    }

    return AiClientException(
      kind: AiErrorKind.serverError,
      statusCode: statusCode,
      detail: detail,
      message: detail.isNotEmpty
          ? '接口返回错误（$statusCode）：$detail'
          : '接口服务暂时不可用（HTTP $statusCode），请稍后重试。',
    );
  }

  static String _extractErrorMessage(String body) {
    final trimmed = body.trim();
    if (trimmed.isEmpty) return '';
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map<String, dynamic>) {
        final err = decoded['error'];
        if (err is Map<String, dynamic> && err['message'] is String) {
          return (err['message'] as String).trim();
        }
        if (err is String) return err.trim();
        if (decoded['message'] is String) {
          return (decoded['message'] as String).trim();
        }
      }
    } catch (_) {}
    return trimmed;
  }

  @visibleForTesting
  static AiCompletionResponse parseResponseJsonForTest(String body) =>
      _parseSuccessResponse(body);

  static AiCompletionResponse _parseSuccessResponse(String body) {
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('响应不是 JSON 对象');
    }
    final choices = decoded['choices'];
    if (choices is! List || choices.isEmpty) {
      throw const FormatException('响应缺少 choices');
    }
    final first = choices.first;
    if (first is! Map<String, dynamic>) {
      throw const FormatException('响应 choice 格式异常');
    }
    final message = first['message'];
    if (message is! Map<String, dynamic>) {
      throw const FormatException('响应缺少 message');
    }

    final rawContent = message['content'];
    var content = '';
    if (rawContent is String) {
      content = rawContent.trim();
    } else if (rawContent is List) {
      final parts = <String>[];
      for (final part in rawContent) {
        if (part is Map<String, dynamic> && part['text'] is String) {
          parts.add(part['text'] as String);
        }
      }
      content = parts.join('\n').trim();
    }

    final toolCalls = <AiToolCall>[];
    final rawTools = message['tool_calls'];
    if (rawTools is List) {
      for (var i = 0; i < rawTools.length; i++) {
        final tc = rawTools[i];
        if (tc is! Map<String, dynamic>) continue;
        final fn = tc['function'];
        if (fn is! Map<String, dynamic>) continue;
        final name = fn['name'];
        if (name is! String || name.trim().isEmpty) continue;
        final rawArgs = fn['arguments'];
        final argsJson = rawArgs is String
            ? rawArgs
            : (rawArgs is Map ? jsonEncode(rawArgs) : '{}');
        final id = (tc['id'] is String && (tc['id'] as String).isNotEmpty)
            ? tc['id'] as String
            : 'call_$i';
        toolCalls.add(
          AiToolCall(id: id, name: name.trim(), argumentsJson: argsJson),
        );
      }
    }

    final reasoningContent = message['reasoning_content'] is String
        ? message['reasoning_content'] as String
        : null;

    return AiCompletionResponse(
      content: content,
      toolCalls: toolCalls,
      finishReason: first['finish_reason'] as String?,
      reasoningContent: reasoningContent,
    );
  }
}

Future<({int latencyMs, String modelUsed})> testAiConnection(
  AiAssistantConfig config, {
  AiChatTransport? transport,
}) async {
  final client = transport ?? const HttpAiChatTransport();
  final sw = Stopwatch()..start();
  await client.createChatCompletion(
    config: config,
    messages: const [
      {'role': 'user', 'content': '只回复OK'},
    ],
    timeout: const Duration(seconds: 20),
  );
  sw.stop();
  return (latencyMs: sw.elapsedMilliseconds, modelUsed: config.model.trim());
}
