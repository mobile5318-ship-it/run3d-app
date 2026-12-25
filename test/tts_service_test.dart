import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:run3d/services/tts_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.run3d.run3d/tts');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  group('TtsStatus 상태 배지', () {
    test('네이티브 map 을 그대로 파싱한다', () {
      final status = TtsStatus.fromMap({
        'state': 'READY',
        'ready': true,
        'korean': true,
        'language': 'ko-KR',
        'engine': 'Samsung TTS',
        'enginePackage': 'com.samsung.SMT',
        'lastError': null,
        'mediaVolume': 7,
        'mediaVolumeMax': 15,
        'voice': 'ko-kr-x-ism-local',
      });
      expect(status.ready, true);
      expect(status.korean, true);
      expect(status.language, 'ko-KR');
      expect(status.state, 'READY');
      expect(status.engine, 'Samsung TTS');
      expect(status.enginePackage, 'com.samsung.SMT');
      expect(status.mediaVolume, 7);
      expect(status.mediaVolumeMax, 15);
      expect(status.voice, 'ko-kr-x-ism-local');
      expect(status.voiceLabel, 'ko-kr-x-ism-local');
      expect(status.badgeText, 'TTS 준비됨 · Samsung TTS · 한국어');
    });

    test('보이스가 없으면 기본 보이스로 표시한다', () {
      const status = TtsStatus(ready: true, korean: true, state: 'READY');
      expect(status.voice, isNull);
      expect(status.voiceLabel, '기본 보이스');
    });

    test('배지 문구: 준비됨 · 한국어 음성 없음 · 실패 · 준비 중', () {
      const readyNoKorean = TtsStatus(
        ready: true,
        korean: false,
        state: 'READY',
        engine: 'Speech Services by Google',
      );
      expect(
        readyNoKorean.badgeText,
        'TTS 준비됨 · Speech Services by Google · 한국어 음성 없음',
      );

      const failed = TtsStatus(
        ready: false,
        korean: false,
        state: 'FAILED',
        lastError: 'TTS 초기화 시간 초과 (Samsung TTS)',
      );
      expect(failed.badgeText, 'TTS 초기화 실패 · TTS 초기화 시간 초과 (Samsung TTS)');

      const failedNoReason =
          TtsStatus(ready: false, korean: false, state: 'FAILED');
      expect(failedNoReason.badgeText, 'TTS 초기화 실패');

      const initializing = TtsStatus(
        ready: false,
        korean: false,
        state: 'INITIALIZING',
      );
      expect(initializing.badgeText, 'TTS 준비 중...');

      const none = TtsStatus(ready: false, korean: false, state: 'NONE');
      expect(none.badgeText, 'TTS 준비 중...');
    });

    test('미디어 볼륨이 0이면 배지에 볼륨 안내를 붙인다', () {
      const muted = TtsStatus(
        ready: true,
        korean: true,
        state: 'READY',
        engine: 'Samsung TTS',
        mediaVolume: 0,
      );
      expect(muted.badgeText, 'TTS 준비됨 · Samsung TTS · 미디어 볼륨 0 (볼륨을 올려 주세요)');
    });

    test('엔진 이름이 없으면 기본 TTS 엔진으로 표시하고, map 이 아니면 사용 불가다', () {
      const ready = TtsStatus(ready: true, korean: true, state: 'READY');
      expect(ready.badgeText, 'TTS 준비됨 · 기본 TTS 엔진 · 한국어');

      expect(TtsStatus.fromMap(null), TtsStatus.unavailable);
      expect(TtsStatus.unavailable.ready, false);
      expect(TtsStatus.unavailable.badgeText, startsWith('TTS 초기화 실패'));
    });
  });

  group('TtsSpeakResult 파싱', () {
    test('bool · map · null 응답을 결과로 바꾼다', () {
      expect(TtsSpeakResult.fromPlatform(true).ok, true);
      expect(TtsSpeakResult.fromPlatform(false).ok, false);

      final ok = TtsSpeakResult.fromPlatform({'ok': true, 'error': null});
      expect(ok.ok, true);
      expect(ok.error, isNull);

      final err = TtsSpeakResult.fromPlatform(
          {'ok': false, 'error': '발화 요청 실패 (code=-1)'});
      expect(err.ok, false);
      expect(err.error, '발화 요청 실패 (code=-1)');
      expect(err.cancelled, false);

      final cancelled = TtsSpeakResult.fromPlatform(
        {'ok': false, 'error': '중지됨', 'cancelled': true},
      );
      expect(cancelled.ok, false);
      expect(cancelled.cancelled, true);

      final unknown = TtsSpeakResult.fromPlatform(null);
      expect(unknown.ok, false);
      expect(unknown.error, isNotEmpty);
    });
  });

  group('TtsService MethodChannel 연동', () {
    test('speak 는 text · flush 를 보내고 결과를 돌려준다', () async {
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return {'ok': true, 'error': null, 'cancelled': false};
      });

      final service = TtsService();
      final result = await service.speak('1킬로미터 통과', flush: true);
      expect(result.ok, true);
      expect(calls.length, 1);
      expect(calls.first.method, 'speak');
      expect(calls.first.arguments, {'text': '1킬로미터 통과', 'flush': true});
    });

    test('speak 실패 응답은 오류 원인을 그대로 돌려준다', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        return {'ok': false, 'error': 'TTS 엔진 초기화 시간 초과', 'cancelled': false};
      });
      final service = TtsService();
      final result = await service.speak('테스트');
      expect(result.ok, false);
      expect(result.error, 'TTS 엔진 초기화 시간 초과');
    });

    test('빈 문장은 채널을 부르지 않고 실패로 돌려준다', () async {
      var called = false;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        called = true;
        return {'ok': true};
      });
      final service = TtsService();
      final result = await service.speak('   ');
      expect(result.ok, false);
      expect(called, false);
    });

    test('ensureReady · status 는 상태 map 을 파싱한다', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'ensureReady') {
          return {
            'state': 'READY',
            'ready': true,
            'korean': true,
            'language': 'ko-KR',
            'engine': 'Samsung TTS',
          };
        }
        if (call.method == 'status') {
          return {
            'state': 'FAILED',
            'ready': false,
            'korean': false,
            'lastError': '엔진 초기화 실패 (기기 기본 엔진, code=-1)',
          };
        }
        return null;
      });
      final service = TtsService();
      final ready = await service.ensureReady();
      expect(ready.ready, true);
      expect(ready.engine, 'Samsung TTS');
      expect(ready.badgeText, 'TTS 준비됨 · Samsung TTS · 한국어');

      final failed = await service.status();
      expect(failed.ready, false);
      expect(failed.badgeText, 'TTS 초기화 실패 · 엔진 초기화 실패 (기기 기본 엔진, code=-1)');
    });

    test('네이티브 채널이 없으면 예외 없이 사용 불가로 돌려준다', () async {
      final service = TtsService(
          channel: const MethodChannel('com.run3d.run3d/tts-missing'));
      final speak = await service.speak('안내');
      expect(speak.ok, false);
      expect(speak.error, isNotNull);

      final status = await service.status();
      expect(status.ready, false);
      expect(status, TtsStatus.unavailable);

      final ready = await service.ensureReady();
      expect(ready.ready, false);

      await service.stop(); // 예외를 던지지 않는다.
    });

    test('stop 은 stop 메서드를 보낸다', () async {
      final methods = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        methods.add(call.method);
        return null;
      });
      await TtsService().stop();
      expect(methods, ['stop']);
    });
  });
}
