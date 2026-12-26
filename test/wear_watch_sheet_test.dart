import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:run3d/services/wear_watch_service.dart';
import 'package:run3d/widgets/wear_watch_sheet.dart';

void _usePhoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(WearWatchService.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
  });

  Widget wrap(WearWatchService wear) {
    return MaterialApp(
      theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
      home: Scaffold(
        backgroundColor: const Color(0xFF0D1219),
        body: WearWatchSheet(wear: wear, liveRefresh: false),
      ),
    );
  }

  group('갤럭시 워치 연동 시트 (WearWatchSheet)', () {
    testWidgets('연결된 워치가 없으면 안내를 보여 주고, 다시 확인을 누르면 연결된 워치를 보여 준다',
        (tester) async {
      _usePhoneSize(tester);
      var hasWatch = false;
      var pingCalls = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'getConnectedWatch':
            return hasWatch
                ? <dynamic>[
                    {
                      'id': 'node-1',
                      'displayName': 'Galaxy Watch6 Classic',
                      'nearby': true,
                    },
                  ]
                : <dynamic>[];
          case 'requestPing':
            pingCalls++;
            return hasWatch ? 1 : 0;
        }
        return null;
      });

      final wear = WearWatchService();
      await tester.pumpWidget(wrap(wear));
      await tester.pumpAndSettle();

      expect(find.text('갤럭시 워치 연동'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('wear-connection-status'))).data,
        '연결된 워치가 없어요',
      );
      expect(find.textContaining('Galaxy Wearable 앱에서 워치를 폰에 연결'), findsOneWidget);
      expect(find.text('헬스 커넥트 자동 동기화 안내'), findsOneWidget);
      expect(pingCalls, 0); // 워치가 없으면 핑을 보내지 않는다.

      // 워치가 연결됐다고 가정하고 다시 확인.
      hasWatch = true;
      await tester.tap(find.byKey(const ValueKey('wear-refresh')));
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(const ValueKey('wear-connection-status'))).data,
        '워치 연결됨 (1대)',
      );
      expect(find.text('Galaxy Watch6 Classic'), findsOneWidget);
      expect(find.text('가까이 있음'), findsOneWidget);
      expect(pingCalls, 1);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('wear-ping-status'))).data,
        contains('워치 앱에 신호를 보냈어요'),
      );
      wear.dispose();
    });

    testWidgets('실시간 동기화 상태: 마지막 전송 · 워치 명령 · 워치 심박수를 보여 준다', (tester) async {
      _usePhoneSize(tester);
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getConnectedWatch') return <dynamic>[];
        return 0;
      });

      final wear = WearWatchService()
        ..lastStateSentAt = DateTime(2026, 12, 26, 7, 5, 9)
        ..lastCommand = WearCommand.pause
        ..lastCommandAt = DateTime(2026, 12, 26, 7, 6, 30)
        ..lastHeartRate = 142
        ..lastHeartRateAt = DateTime(2026, 12, 26, 7, 6, 31);

      await tester.pumpWidget(wrap(wear));
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(const ValueKey('wear-last-sent'))).data,
        '07:05:09',
      );
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('wear-last-command'))).data,
        '일시정지 · 07:06:30',
      );
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('wear-last-heart-rate'))).data,
        '142 bpm · 07:06:31',
      );
      expect(find.textContaining('러닝 중에는 폰의 시간 · 거리 · 페이스 · 심박수를 워치로 보내고'), findsOneWidget);
      expect(find.textContaining('헬스 커넥트에 기록된 러닝은'), findsOneWidget);
      wear.dispose();
    });

    testWidgets('아직 동기화 기록이 없으면 "아직 없음"을 보여 준다', (tester) async {
      _usePhoneSize(tester);
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getConnectedWatch') return <dynamic>[];
        return 0;
      });
      final wear = WearWatchService();
      await tester.pumpWidget(wrap(wear));
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(const ValueKey('wear-last-sent'))).data,
        contains('아직 없음'),
      );
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('wear-last-command'))).data,
        '아직 없음',
      );
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('wear-last-heart-rate'))).data,
        '아직 없음',
      );
      wear.dispose();
    });
  });
}
