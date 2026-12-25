import 'package:flutter/services.dart';

/// 네이티브 Android TTS 채널(`com.run3d.run3d/tts`)의 상태.
class TtsStatus {
  final bool ready;
  final bool korean;
  final String? language;
  final String? state;

  const TtsStatus({
    required this.ready,
    required this.korean,
    this.language,
    this.state,
  });

  static const TtsStatus unavailable = TtsStatus(ready: false, korean: false);

  factory TtsStatus.fromMap(Object? raw) {
    if (raw is! Map) return unavailable;
    return TtsStatus(
      ready: raw['ready'] == true,
      korean: raw['korean'] == true,
      language: raw['language'] as String?,
      state: raw['state'] as String?,
    );
  }
}

/// 화면이 꺼져 있어도 발화하는 Android 네이티브 TextToSpeech 래퍼.
///
/// - 네이티브(`TtsSpeaker`)가 applicationContext 기준으로 TTS 엔진을 붙잡고 있어
///   화면이 꺼지거나 앱이 백그라운드로 가도 포그라운드 위치 서비스와 함께 발화가 유지된다.
/// - TTS 미설치 · 권한 · 엔진 오류가 나도 예외를 던지지 않고 `false`로 돌려준다.
class TtsService {
  TtsService({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel('com.run3d.run3d/tts');

  final MethodChannel _channel;

  /// [text]를 읽는다. [flush]가 true면 대기 중인 안내를 끊고 바로 읽는다.
  Future<bool> speak(String text, {bool flush = false}) async {
    if (text.trim().isEmpty) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('speak', {
        'text': text,
        'flush': flush,
      });
      return ok ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// TTS 엔진 초기화를 기다리고 준비 상태를 돌려준다. (테스트 버튼용)
  Future<TtsStatus> ensureReady() async {
    try {
      final map =
          await _channel.invokeMethod<Map<Object?, Object?>>('ensureReady');
      return TtsStatus.fromMap(map);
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
