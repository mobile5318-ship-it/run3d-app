import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:run3d/services/wear_watch_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(WearWatchService.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const codec = StandardMethodCodec();

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
  });

  Future<void> simulateFromNative(String method, Object? arguments) async {
    await messenger.handlePlatformMessage(
      WearWatchService.channelName,
      codec.encodeMethodCall(MethodCall(method, arguments)),
      (ByteData? data) {},
    );
  }

  group('WearWatchService (MethodChannel com.run3d.run3d/wear)', () {
    test('워치 명령 문자열을 WearCommand 로 바꾼다', () {
      expect(parseWearCommand('start'), WearCommand.start);
      expect(parseWearCommand('PAUSE'), WearCommand.pause);
      expect(parseWearCommand(' continue '), WearCommand.resume);
      expect(parseWearCommand('stop'), WearCommand.stop);
      expect(parseWearCommand('unknown'), isNull);
      expect(parseWearCommand(null), isNull);
      expect(WearCommand.start.label, '시작');
      expect(WearCommand.pause.label, '일시정지');
      expect(WearCommand.resume.label, '재개');
      expect(WearCommand.stop.label, '종료');
    });

    test('WearRunState 를 맵으로 보내고 다시 읽는다', () {
      const state = WearRunState(
        status: 'running',
        distanceMeters: 1234.567,
        elapsedSeconds: 300.25,
        paceSecondsPerKm: 312.5,
        heartRate: 142,
      );
      final map = state.toMap();
      expect(map['status'], 'running');
      expect(map['distanceMeters'], 1234.57);
      expect(map['elapsedSeconds'], 300.3);
      expect(map['paceSecondsPerKm'], 312.5);
      expect(map['heartRate'], 142);
      expect(state.isActive, isTrue);

      final parsed = parseWearRunState(map)!;
      expect(parsed.status, 'running');
      expect(parsed.isActive, isTrue);
      expect(parsed.distanceMeters, closeTo(1234.57, 1e-9));
      expect(parsed.elapsedSeconds, closeTo(300.3, 1e-9));
      expect(parsed.paceSecondsPerKm, 312.5);
      expect(parsed.heartRate, 142);
      expect(parseWearRunState('nope'), isNull);
      expect(const WearRunState().isActive, isFalse);
    });

    test('getConnectedWatch: 연결된 워치 목록을 읽는다 (빈 이름 · 잘못된 항목 처리)', () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getConnectedWatch') {
          return <dynamic>[
            {'id': 'node-1', 'displayName': 'Galaxy Watch6 Classic', 'nearby': true},
            {'id': 'node-2', 'displayName': '', 'nearby': false},
            {'bad': true},
          ];
        }
        return null;
      });
      final service = WearWatchService();
      final watches = await service.getConnectedWatch();
      expect(watches, hasLength(2));
      expect(watches[0].id, 'node-1');
      expect(watches[0].displayName, 'Galaxy Watch6 Classic');
      expect(watches[0].nearby, isTrue);
      expect(watches[1].displayName, 'Galaxy Watch');
      expect(watches[1].nearby, isFalse);
      service.dispose();
    });

    test('네이티브가 없으면(플러그인 없음) 빈 목록 · 0 을 돌려준다', () async {
      messenger.setMockMethodCallHandler(channel, null);
      final service = WearWatchService();
      expect(await service.getConnectedWatch(), isEmpty);
      expect(await service.sendRunState(const WearRunState()), 0);
      expect(await service.requestPing(), 0);
      expect(service.lastStateSentAt, isNull);
      service.dispose();
    });

    test('sendRunState: 러닝 상태 맵을 네이티브로 보내고 전달된 워치 수를 받는다', () async {
      MethodCall? captured;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'sendRunState') {
          captured = call;
          return 1;
        }
        if (call.method == 'requestPing') return 1;
        return null;
      });
      final service = WearWatchService();
      final sent = await service.sendRunState(
        const WearRunState(
          status: 'running',
          distanceMeters: 500,
          elapsedSeconds: 120,
          paceSecondsPerKm: 300,
          heartRate: 150,
        ),
      );
      expect(sent, 1);
      expect(captured!.method, 'sendRunState');
      final args = Map<String, dynamic>.from(captured!.arguments as Map);
      expect(args['status'], 'running');
      expect(args['distanceMeters'], 500.0);
      expect(args['elapsedSeconds'], 120.0);
      expect(args['paceSecondsPerKm'], 300.0);
      expect(args['heartRate'], 150);
      expect(service.lastStateSentAt, isNotNull);

      expect(await service.requestPing(), 1);
      service.dispose();
    });

    test('워치에서 온 명령(start/pause/resume/stop)과 심박수를 스트림 · 마지막 상태에 반영한다', () async {
      final service = WearWatchService();
      service.attach();
      final commands = <WearCommand>[];
      final rates = <int>[];
      final sub1 = service.commands.listen(commands.add);
      final sub2 = service.heartRates.listen(rates.add);

      await simulateFromNative('onWatchCommand', {'cmd': 'pause'});
      await simulateFromNative('onWatchCommand', {'cmd': 'stop'});
      await simulateFromNative('onWatchCommand', {'cmd': 'bogus'});
      await simulateFromNative('onWatchHeartRate', {'bpm': 148});
      await simulateFromNative('onWatchHeartRate', {'bpm': 5}); // 비정상 값 무시
      await Future<void>.delayed(Duration.zero);

      expect(commands, [WearCommand.pause, WearCommand.stop]);
      expect(rates, [148]);
      expect(service.lastCommand, WearCommand.stop);
      expect(service.lastCommandAt, isNotNull);
      expect(service.lastHeartRate, 148);
      expect(service.lastHeartRateAt, isNotNull);

      await sub1.cancel();
      await sub2.cancel();
      service.dispose();
    });
  });
}
