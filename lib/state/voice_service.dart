import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// One engine per application. Views subscribe without owning plugin callbacks.
abstract class VoiceEngine {
  Future<bool> initialize({
    required void Function(String) onStatus,
    required void Function(String) onError,
  });
  Future<void> listen({
    required bool onDevice,
    required void Function(String, bool) onResult,
  });
  Future<void> stop();
  Future<void> cancel();
}

class SystemVoiceEngine implements VoiceEngine {
  final SpeechToText _speech = SpeechToText();

  @override
  Future<bool> initialize({
    required void Function(String) onStatus,
    required void Function(String) onError,
  }) => _speech.initialize(
    onStatus: onStatus,
    onError: (error) => onError(error.errorMsg),
  );

  @override
  Future<void> listen({
    required bool onDevice,
    required void Function(String, bool) onResult,
  }) async {
    // speech_to_text 7.5 listen() completes with null, not a started boolean.
    await _speech.listen(
      onResult: (result) =>
          onResult(result.recognizedWords, result.finalResult),
      listenOptions: SpeechListenOptions(
        onDevice: onDevice,
        partialResults: true,
        localeId: 'zh_CN',
        listenMode: ListenMode.dictation,
        listenFor: const Duration(seconds: 30),
        pauseFor: const Duration(seconds: 3),
      ),
    );
  }

  @override
  Future<void> stop() => _speech.stop();
  @override
  Future<void> cancel() => _speech.cancel();
}

enum VoicePhase { idle, preparing, listening, finalizing, review, error }

class VoiceService extends ChangeNotifier {
  VoiceService({VoiceEngine? engine, this.beforeStart})
    : _engine = engine ?? SystemVoiceEngine();
  static final shared = VoiceService(
    beforeStart: () => SchedulerBinding.instance.endOfFrame,
  );
  final VoiceEngine _engine;
  final Future<void> Function()? beforeStart;
  VoicePhase phase = VoicePhase.idle;
  String transcript = '';
  String? error;
  bool systemMode = false;
  bool isFinal = false;
  bool slowStart = false;
  bool _initialized = false;
  bool _disposed = false;
  int _sessionId = 0;
  int? _activeSessionId;
  Future<bool>? _initializing;
  Future<void>? _starting;
  Future<void>? _canceling;
  Timer? _startupTimer;
  Timer? _slowTimer;
  Timer? _finalTimer;

  bool get busy =>
      phase == VoicePhase.preparing ||
      phase == VoicePhase.listening ||
      phase == VoicePhase.finalizing;
  String get modeLabel => systemMode ? '系统识别 · 可能联网' : '请求本机识别';

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> start({bool? useSystem}) async {
    // Do not overlap native listen calls or reuse callbacks during cancellation.
    if (busy || _starting != null || _disposed) return;
    if (useSystem != null) systemMode = useSystem;
    final id = ++_sessionId;
    _activeSessionId = null;
    transcript = '';
    error = null;
    isFinal = false;
    slowStart = false;
    phase = VoicePhase.preparing;
    _notify();
    _slowTimer = Timer(const Duration(seconds: 2), () {
      if (_valid(id) && phase == VoicePhase.preparing) {
        slowStart = true;
        _notify();
      }
    });
    _startupTimer = Timer(const Duration(seconds: 5), () {
      if (_valid(id) && phase == VoicePhase.preparing) {
        _fail('语音服务启动较慢，请重试或打字');
      }
    });
    final operation = _start(id);
    _starting = operation;
    try {
      await operation;
    } finally {
      if (identical(_starting, operation)) _starting = null;
    }
  }

  bool _valid(int id) => !_disposed && id == _sessionId;

  bool get _hasActiveSession =>
      !_disposed &&
      busy &&
      _canceling == null &&
      _activeSessionId != null &&
      _activeSessionId == _sessionId;

  Future<void> _start(int id) async {
    try {
      if (_canceling != null) await _canceling;
      if (!_valid(id)) return;
      // Let the preparing state paint before the platform service initializes.
      await (beforeStart?.call() ?? Future<void>.delayed(Duration.zero));
      if (!_valid(id)) return;
      if (!_initialized) {
        _initializing ??= _engine.initialize(
          onStatus: _status,
          onError: _error,
        );
        try {
          _initialized = await _initializing!;
        } finally {
          _initializing = null;
        }
      }
      if (!_valid(id)) return;
      if (!_initialized) {
        _fail('麦克风未授权或设备没有语音服务');
        return;
      }
      _activeSessionId = id;
      await _engine.listen(
        onDevice: !systemMode,
        onResult: (words, finalResult) {
          if (!_valid(id) || !busy) return;
          final trimmed = words.trim();
          if (trimmed.isNotEmpty) {
            transcript = trimmed;
            if (phase == VoicePhase.preparing) {
              _startupTimer?.cancel();
              _slowTimer?.cancel();
              phase = VoicePhase.listening;
            }
          }
          isFinal = finalResult;
          if (finalResult) {
            _finish();
          } else {
            _notify();
          }
        },
      );
      if (!_valid(id)) {
        await _engine.cancel();
      }
      // Native status/result callbacks, not the return value, drive listening.
    } catch (_) {
      if (_valid(id)) _fail('语音识别暂时不可用，请重试或打字');
    }
  }

  void _status(String status) {
    if (!_hasActiveSession) return;
    if (status == 'listening' && phase == VoicePhase.preparing) {
      _startupTimer?.cancel();
      _slowTimer?.cancel();
      phase = VoicePhase.listening;
      _notify();
    } else if (status == 'done' || status == 'notListening') {
      if (phase == VoicePhase.preparing) return;
      phase = VoicePhase.finalizing;
      _waitForFinal();
      _notify();
    }
  }

  void _error(String raw) {
    if (!_hasActiveSession) return;
    if (raw.contains('permission')) {
      _fail('麦克风未授权，请在系统设置中允许麦克风');
    } else if (raw.contains('no_match') || raw.contains('speech_timeout')) {
      if (transcript.isNotEmpty) {
        _finish();
      } else {
        _fail('没听清，原来的文字还在');
      }
    } else if (raw.contains('network')) {
      _fail(systemMode ? '系统识别连接失败，请重试或打字' : '本机识别不可用，可选择系统识别');
    } else {
      _fail(systemMode ? '系统识别暂时不可用，请重试或打字' : '本机识别不可用，可选择系统识别');
    }
  }

  Future<void> stop() async {
    if (phase == VoicePhase.preparing) {
      // Release during initialization invalidates this session before listen.
      await cancel();
      return;
    }
    if (phase != VoicePhase.listening) return;
    phase = VoicePhase.finalizing;
    _waitForFinal();
    _notify();
    try {
      await _engine.stop();
    } catch (_) {
      if (phase == VoicePhase.finalizing) _finish();
    }
  }

  void _waitForFinal() {
    _finalTimer?.cancel();
    _finalTimer = Timer(const Duration(seconds: 3), _finish);
  }

  void _finish() {
    if (!busy || _disposed) return;
    _activeSessionId = null;
    _clearTimers();
    phase = transcript.isEmpty ? VoicePhase.error : VoicePhase.review;
    if (transcript.isEmpty) error = '没听清，原来的文字还在';
    _notify();
  }

  void _fail(String message) {
    ++_sessionId;
    _activeSessionId = null;
    _clearTimers();
    phase = VoicePhase.error;
    error = message;
    _cancelNative();
    _notify();
  }

  Future<void> _cancelNative() async {
    final operation = _engine.cancel().catchError((Object _) {});
    _canceling = operation;
    await operation;
    if (identical(_canceling, operation)) _canceling = null;
  }

  Future<void> cancel() async {
    ++_sessionId;
    _activeSessionId = null;
    _clearTimers();
    phase = VoicePhase.idle;
    transcript = '';
    error = null;
    _notify();
    await _cancelNative();
  }

  void _clearTimers() {
    _startupTimer?.cancel();
    _slowTimer?.cancel();
    _finalTimer?.cancel();
  }

  @override
  void dispose() {
    _disposed = true;
    ++_sessionId;
    _activeSessionId = null;
    _clearTimers();
    unawaited(_cancelNative());
    super.dispose();
  }
}
