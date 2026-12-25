import 'package:flutter/services.dart';

/// 네이티브 Android TTS 채널(`com.run3d.run3d/tts`)의 상태.
///
/// 시작 화면의 TTS 상태 배지에 연결된 엔진 이름 · 초기화 성공 여부 · 오류 원인을
/// 그대로 보여 줄 수 있게 네이티브 `TtsSpeaker.status()` 값을 담는다.
class TtsStatus {
  /// TTS 엔진이 초기화되어 발화할 수 있는지.
  final bool ready;

  /// 한국어 음성을 사용할 수 있는지.
  final bool korean;

  /// 실제로 설정된 음성 언어 태그. 예: `ko-KR`
  final String? language;

  /// 네이티브 초기화 상태. `NONE` · `INITIALIZING` · `READY` · `FAILED`
  final String? state;

  /// 연결된 TTS 엔진 표시 이름. 예: `Samsung TTS`, `Speech Services by Google`
  final String? engine;

  /// 연결된 TTS 엔진 패키지 이름. 예: `com.samsung.SMT`
  final String? enginePackage;

  /// 마지막 오류 원인.
  final String? lastError;

  /// 현재 미디어 볼륨 (TTS 가 나가는 스트림).
  final int? mediaVolume;

  /// 미디어 최대 볼륨.
  final int? mediaVolumeMax;

  /// 현재 선택된 TTS 보이스 이름. 예: `ko-kr-x-ism-local` (v1.6.0 여성 아나운서 보이스)
  final String? voice;

  const TtsStatus({
    required this.ready,
    required this.korean,
    this.language,
    this.state,
    this.engine,
    this.enginePackage,
    this.lastError,
    this.mediaVolume,
    this.mediaVolumeMax,
    this.voice,
  });

  static const TtsStatus unavailable = TtsStatus(
    ready: false,
    korean: false,
    state: 'UNAVAILABLE',
    lastError: '네이티브 TTS 채널에 연결할 수 없어요',
  );

  factory TtsStatus.fromMap(Object? raw) {
    if (raw is! Map) return unavailable;
    int? asInt(Object? v) => v is num ? v.toInt() : null;
    String? asString(Object? v) => v is String ? v : null;
    return TtsStatus(
      ready: raw['ready'] == true,
      korean: raw['korean'] == true,
      language: asString(raw['language']),
      state: asString(raw['state']),
      engine: asString(raw['engine']),
      enginePackage: asString(raw['enginePackage']),
      lastError: asString(raw['lastError']),
      mediaVolume: asInt(raw['mediaVolume']),
      mediaVolumeMax: asInt(raw['mediaVolumeMax']),
      voice: asString(raw['voice']),
    );
  }

  /// 보이스 이름 표기. 없으면 `기본 보이스`.
  String get voiceLabel {
    final v = voice?.trim();
    if (v == null || v.isEmpty) return '기본 보이스';
    return v;
  }

  /// 화면 배지에 보여 줄 한 줄 설명.
  String get badgeText {
    if (state == 'INITIALIZING' || state == 'NONE') return 'TTS 준비 중...';
    if (!ready) {
      final reason = lastError?.trim();
      if (reason == null || reason.isEmpty) return 'TTS 초기화 실패';
      return 'TTS 초기화 실패 · $reason';
    }
    final name = (engine != null && engine!.trim().isNotEmpty)
        ? engine!.trim()
        : '기본 TTS 엔진';
    if (mediaVolume != null && mediaVolume == 0) {
      return 'TTS 준비됨 · $name · 미디어 볼륨 0 (볼륨을 올려 주세요)';
    }
    return korean ? 'TTS 준비됨 · $name · 한국어' : 'TTS 준비됨 · $name · 한국어 음성 없음';
  }
}

/// 발화 요청 결과.
class TtsSpeakResult {
  /// 엔진이 발화 요청을 받아들였는지.
  final bool ok;

  /// 실패 원인.
  final String? error;

  /// 중지(`stop`) 등으로 취소돼 실패가 아닌 정상 취소인지.
  final bool cancelled;

  const TtsSpeakResult({required this.ok, this.error, this.cancelled = false});

  static const TtsSpeakResult queued = TtsSpeakResult(ok: true);

  static const TtsSpeakResult failed =
      TtsSpeakResult(ok: false, error: '발화하지 못했어요');

  static const TtsSpeakResult cancelledResult =
      TtsSpeakResult(ok: false, error: '중지됨', cancelled: true);

  factory TtsSpeakResult.fromPlatform(Object? raw) {
    if (raw is bool) {
      return raw ? queued : failed;
    }
    if (raw is Map) {
      final ok = raw['ok'] == true;
      if (ok) return queued;
      final error = raw['error'];
      final message =
          (error is String && error.trim().isNotEmpty) ? error : '발화하지 못했어요';
      return TtsSpeakResult(
        ok: false,
        error: message,
        cancelled: raw['cancelled'] == true,
      );
    }
    return failed;
  }

  @override
  String toString() =>
      'TtsSpeakResult(ok: $ok, error: $error, cancelled: $cancelled)';
}

/// 화면이 꺼져 있어도 발화하는 Android 네이티브 TextToSpeech 래퍼.
///
/// - 네이티브(`TtsSpeaker`)가 applicationContext 기준으로 TTS 엔진을 붙잡고 있어
///   화면이 꺼지거나 앱이 백그라운드로 가도 포그라운드 위치 서비스와 함께 발화가 유지된다.
/// - TTS 미설치 · 권한 · 엔진 오류가 나도 예외를 던지지 않고 결과로 돌려준다.
class TtsService {
  TtsService({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel('com.run3d.run3d/tts');

  final MethodChannel _channel;

  /// [text]를 읽는다. [flush]가 true면 대기 중인 안내를 끊고 바로 읽는다.
  Future<TtsSpeakResult> speak(String text, {bool flush = false}) async {
    if (text.trim().isEmpty) {
      return const TtsSpeakResult(ok: false, error: '읽을 문장이 비어 있어요');
    }
    try {
      final raw = await _channel.invokeMethod<Object?>('speak', {
        'text': text,
        'flush': flush,
      });
      return TtsSpeakResult.fromPlatform(raw);
    } on MissingPluginException {
      return const TtsSpeakResult(
        ok: false,
        error: '네이티브 TTS 채널을 찾을 수 없어요',
      );
    } on PlatformException catch (e) {
      return TtsSpeakResult(ok: false, error: e.message ?? '발화 오류');
    } catch (_) {
      return TtsSpeakResult.failed;
    }
  }

  /// TTS 엔진 초기화를 기다리고 준비 상태를 돌려준다. (테스트 버튼 · 상태 배지용)
  Future<TtsStatus> ensureReady() async {
    try {
      final raw = await _channel.invokeMethod<Object?>('ensureReady');
      return TtsStatus.fromMap(raw);
    } on MissingPluginException {
      return TtsStatus.unavailable;
    } catch (_) {
      return TtsStatus.unavailable;
    }
  }

  /// 현재 TTS 상태를 읽는다. (초기화를 새로 시작하지 않음)
  Future<TtsStatus> status() async {
    try {
      final raw = await _channel.invokeMethod<Object?>('status');
      return TtsStatus.fromMap(raw);
    } on MissingPluginException {
      return TtsStatus.unavailable;
    } catch (_) {
      return TtsStatus.unavailable;
    }
  }

  /// 지금 읽고 있거나 대기 중인 안내를 멈춘다.
  Future<void> stop() async {
    try {
      await _channel.invokeMethod<void>('stop');
    } catch (_) {
      // 멈추기 실패는 무시한다.
    }
  }
}
