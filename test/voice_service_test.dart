import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:jianzhang/state/voice_service.dart';

class FakeVoiceEngine implements VoiceEngine {
  Completer<bool>? initialization;
  void Function(String)? status;
  void Function(String)? error;
  void Function(String, bool)? result;
  int initialized = 0;
  int listened = 0;
  int canceled = 0;
  int stopped = 0;

  @override
  Future<bool> initialize({
    required void Function(String) onStatus,
    required void Function(String) onError,
  }) async {
    initialized++;
    status = onStatus;
    error = onError;
    return initialization == null ? true : initialization!.future;
  }

  @override
  Future<void> listen({
    required bool onDevice,
    required void Function(String, bool) onResult,
  }) async {
    listened++;
    result = onResult;
    status!('listening');
  }

  @override
  Future<void> stop() async {
    stopped++;
  }

  @override
  Future<void> cancel() async {
    canceled++;
  }
}

void main() {
  test('首帧等待时取消，不迟到初始化或请求权限', () async {
    final frame = Completer<void>();
    final engine = FakeVoiceEngine();
    final voice = VoiceService(engine: engine, beforeStart: () => frame.future);
    addTearDown(voice.dispose);
    final operation = voice.start();
    await voice.cancel();
    frame.complete();
    await operation;
    expect(engine.initialized, 0);
    expect(engine.listened, 0);
  });

  test('初始化中松手，不在授权或初始化完成后迟到开麦', () async {
    final engine = FakeVoiceEngine()..initialization = Completer<bool>();
    final voice = VoiceService(engine: engine);
    addTearDown(voice.dispose);
    final start = voice.start();
    await Future<void>.delayed(Duration.zero);
    expect(voice.phase, VoicePhase.preparing);
    await voice.stop();
    engine.initialization!.complete(true);
    await start;
    expect(engine.listened, 0);
    expect(voice.phase, VoicePhase.idle);
  });

  test('listen无返回值仍按状态进入识别；结束后等待最终结果', () async {
    final engine = FakeVoiceEngine();
    final voice = VoiceService(engine: engine);
    addTearDown(voice.dispose);
    await voice.start();
    expect(voice.phase, VoicePhase.listening);
    engine.result!('午饭二十五块', false);
    await voice.stop();
    expect(voice.phase, VoicePhase.finalizing);
    engine.result!('午饭二十五块微信', true);
    expect(voice.phase, VoicePhase.review);
    expect(voice.transcript, '午饭二十五块微信');
    expect(voice.isFinal, isTrue);
  });

  test('关闭后旧结果不写回，新会话复用初始化回调', () async {
    final engine = FakeVoiceEngine();
    final voice = VoiceService(engine: engine);
    addTearDown(voice.dispose);
    await voice.start();
    final oldResult = engine.result!;
    await voice.cancel();
    await voice.start();
    oldResult('旧账999元', true);
    expect(voice.transcript, isEmpty);
    expect(voice.phase, VoicePhase.listening);
    engine.result!('新账25元', true);
    expect(voice.transcript, '新账25元');
    expect(engine.initialized, 1);
  });

  test('系统识别需显式选择，错误不自动改变模式', () async {
    final engine = FakeVoiceEngine();
    final voice = VoiceService(engine: engine);
    addTearDown(voice.dispose);
    await voice.start();
    engine.error!('error_network');
    expect(voice.systemMode, isFalse);
    expect(voice.phase, VoicePhase.error);
    await voice.start(useSystem: true);
    expect(voice.systemMode, isTrue);
    expect(voice.modeLabel, contains('可能联网'));
  });
}
