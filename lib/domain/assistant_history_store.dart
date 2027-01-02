import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

class StoredAssistantMessage {
  const StoredAssistantMessage({
    required this.isUser,
    required this.text,
    this.scopeLabel = '',
    this.rawQuery,
    this.hasImage = false,
    this.entryIds = const [],
    this.appliedSummary,
    this.isAiTurn = false,
    this.followUps = const [],
  });

  final bool isUser;
  final String text;
  final String scopeLabel;
  final String? rawQuery;
  final bool hasImage;
  final List<int> entryIds;
  final String? appliedSummary;
  final bool isAiTurn;
  final List<String> followUps;

  Map<String, dynamic> toJson() => {
    'isUser': isUser,
    'text': text,
    'scopeLabel': scopeLabel,
    if (rawQuery != null) 'rawQuery': rawQuery,
    'hasImage': hasImage,
    if (entryIds.isNotEmpty) 'entryIds': entryIds,
    if (appliedSummary != null) 'appliedSummary': appliedSummary,
    'isAiTurn': isAiTurn,
    if (followUps.isNotEmpty) 'followUps': followUps,
  };

  static StoredAssistantMessage? fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    final isUser = raw['isUser'];
    final text = raw['text'];
    if (isUser is! bool || text is! String) return null;
    final rawIds = raw['entryIds'];
    final entryIds = <int>[];
    if (rawIds is List) {
      for (final item in rawIds) {
        if (item is int) entryIds.add(item);
      }
    }
    final rawFollowUps = raw['followUps'];
    final followUps = <String>[];
    if (rawFollowUps is List) {
      for (final item in rawFollowUps) {
        if (item is String && item.trim().isNotEmpty) followUps.add(item);
      }
    }
    return StoredAssistantMessage(
      isUser: isUser,
      text: text,
      scopeLabel: raw['scopeLabel'] is String ? raw['scopeLabel'] as String : '',
      rawQuery: raw['rawQuery'] is String ? raw['rawQuery'] as String : null,
      hasImage: raw['hasImage'] == true,
      entryIds: entryIds,
      appliedSummary: raw['appliedSummary'] is String
          ? raw['appliedSummary'] as String
          : null,
      isAiTurn: raw['isAiTurn'] == true,
      followUps: followUps,
    );
  }
}

/// 独立于 SQLite 的小助手聊天记录本地存储，不污染 `.sqlite` 备份体积。
class AssistantHistoryStore {
  AssistantHistoryStore._({this._file});

  static const int maxMessages = 60;

  factory AssistantHistoryStore.forDatabasePath(String databasePath) {
    if (databasePath == ':memory:') {
      return AssistantHistoryStore._();
    }
    final dir = p.dirname(databasePath);
    return AssistantHistoryStore._(
      file: File(p.join(dir, '.assistant_history.json')),
    );
  }

  final File? _file;
  List<StoredAssistantMessage> _memory = const [];

  List<StoredAssistantMessage> load() {
    final file = _file;
    if (file == null) return List<StoredAssistantMessage>.of(_memory);
    try {
      if (!file.existsSync()) return const [];
      final raw = file.readAsStringSync();
      if (raw.trim().isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final result = <StoredAssistantMessage>[];
      for (final item in decoded) {
        final msg = StoredAssistantMessage.fromJson(item);
        if (msg != null) result.add(msg);
      }
      return result;
    } catch (_) {
      return const [];
    }
  }

  void save(List<StoredAssistantMessage> messages) {
    final trimmed = messages.length > maxMessages
        ? messages.sublist(messages.length - maxMessages)
        : List<StoredAssistantMessage>.of(messages);
    final file = _file;
    if (file == null) {
      _memory = trimmed;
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
        jsonEncode([for (final m in trimmed) m.toJson()]),
        flush: true,
      );
      if (file.existsSync()) {
        file.deleteSync();
      }
      tmpFile.renameSync(file.path);
    } catch (_) {
      // 持久化异常不阻断聊天交互
    }
  }

  void clear() {
    final file = _file;
    if (file == null) {
      _memory = const [];
      return;
    }
    try {
      if (file.existsSync()) file.deleteSync();
    } catch (_) {}
  }
}
