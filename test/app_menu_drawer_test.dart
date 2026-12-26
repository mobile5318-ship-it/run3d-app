import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:run3d/services/tts_service.dart';
import 'package:run3d/widgets/app_menu_drawer.dart';
import 'package:run3d/widgets/voice_status_sheet.dart';

void _usePhoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

const _status = TtsStatus(
  ready: true,
  korean: true,
  language: 'ko-KR',
  state: 'READY',
  engine: 'Samsung TTS',
  enginePackage: 'com.samsung.SMT',
  mediaVolume: 7,
  mediaVolumeMax: 15,
  voice: 'ko-kr-x-ism-local',
);

void main() {
  group('≡ 햄버거 메뉴 (AppMenuDrawer)', () {
    testWidgets('8개 메뉴 항목을 보여 주고, 음성 안내 상태 타일은 숨기며, 탭하면 콜백이 불린다 (v1.9.0)',
        (tester) async {
      _usePhoneSize(tester);
      final taps = <String>[];

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
          home: Scaffold(
            drawer: AppMenuDrawer(
              onHome: () => taps.add('home'),
              onActivity: () => taps.add('activity'),
              onChallenges: () => taps.add('challenges'),
              onGoalShare: () => taps.add('goal-share'),
              onPickGpx: () => taps.add('gpx'),
              onHealthConnect: () => taps.add('health'),
              onLoadSample: () => taps.add('sample'),
              onWearWatch: () => taps.add('wear'),
            ),
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  key: const ValueKey('open-drawer'),
                  onPressed: () => Scaffold.of(context).openDrawer(),
                  child: const Text('메뉴 열기 테스트'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey('open-drawer')));
      await tester.pumpAndSettle();

      // 8개 항목.
      expect(find.byKey(const ValueKey('drawer-home')), findsOneWidget);
      expect(find.byKey(const ValueKey('drawer-activity')), findsOneWidget);
      expect(find.byKey(const ValueKey('drawer-challenges')), findsOneWidget);
      expect(find.byKey(const ValueKey('drawer-goal-share')), findsOneWidget);
      expect(find.byKey(const ValueKey('drawer-gpx')), findsOneWidget);
      expect(find.byKey(const ValueKey('drawer-health')), findsOneWidget);
      expect(find.byKey(const ValueKey('drawer-sample')), findsOneWidget);
      expect(find.byKey(const ValueKey('drawer-wear')), findsOneWidget);

      expect(find.text('러닝 시작'), findsOneWidget);
      expect(find.text('활동'), findsOneWidget);
      expect(find.text('챌린지'), findsOneWidget);
      expect(find.text('함께 달리기'), findsOneWidget);
      expect(find.text('목표 공유 · 방 코드로 친구와 실시간'), findsOneWidget);
      expect(find.text('GPX 불러오기'), findsOneWidget);
      expect(find.text('헬스 커넥트'), findsOneWidget);
      expect(find.text('샘플 보기'), findsOneWidget);
      expect(find.text('갤럭시 워치 연동'), findsOneWidget);

      // v1.9.0: 음성 안내 상태 타일은 숨김.
      expect(find.byKey(const ValueKey('drawer-voice')), findsNothing);
      expect(find.text('음성 안내 상태'), findsNothing);

      // 버전 표기 기본값.
      expect(find.text('v1.9.0'), findsOneWidget);

      // 항목을 누르면 콜백이 불리고 메뉴가 닫힌다.
      await tester.tap(find.byKey(const ValueKey('drawer-goal-share')));
      await tester.pumpAndSettle();
      expect(taps, ['goal-share']);

      await tester.tap(find.byKey(const ValueKey('open-drawer')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('drawer-wear')));
      await tester.pumpAndSettle();
      expect(taps, ['goal-share', 'wear']);

      await tester.tap(find.byKey(const ValueKey('open-drawer')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('drawer-challenges')));
      await tester.pumpAndSettle();
      expect(taps, ['goal-share', 'wear', 'challenges']);
    });
  });

  group('음성 안내 상태 시트 (VoiceStatusSheet)', () {
    testWidgets('엔진 · 보이스 · 볼륨을 보여 주고 "다시 확인"으로 상태를 갱신한다', (tester) async {
      _usePhoneSize(tester);
      var refreshCalls = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
          home: Scaffold(
            body: VoiceStatusSheet(
              initialStatus: _status,
              onRefresh: () async {
                refreshCalls++;
                return const TtsStatus(
                  ready: true,
                  korean: true,
                  language: 'ko-KR',
                  state: 'READY',
                  engine: 'Speech Services by Google',
                  enginePackage: 'com.google.android.tts',
                  mediaVolume: 0,
                  mediaVolumeMax: 15,
                  voice: 'ko-kr-x-koc-local',
                );
              },
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('음성 안내 상태'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('voice-status-badge'))).data,
        'TTS 준비됨 · Samsung TTS · 한국어',
      );
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('voice-status-voice'))).data,
        'ko-kr-x-ism-local',
      );
      expect(find.textContaining('Samsung TTS · com.samsung.SMT'), findsOneWidget);
      expect(find.text('7 / 15'), findsOneWidget);
      expect(find.textContaining('피치 1.08'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('voice-status-refresh')));
      await tester.pumpAndSettle();
      expect(refreshCalls, 1);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('voice-status-badge'))).data,
        'TTS 준비됨 · Speech Services by Google · 미디어 볼륨 0 (볼륨을 올려 주세요)',
      );
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('voice-status-voice'))).data,
        'ko-kr-x-koc-local',
      );
      expect(find.textContaining('0 / 15 (볼륨을 올려 주세요)'), findsOneWidget);
    });

    testWidgets('실패 상태면 오류 원인을 보여 준다', (tester) async {
      _usePhoneSize(tester);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
          home: Scaffold(
            body: VoiceStatusSheet(
              initialStatus: const TtsStatus(
                ready: false,
                korean: false,
                state: 'FAILED',
                lastError: 'TTS 초기화 시간 초과',
              ),
              onRefresh: () async => TtsStatus.unavailable,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('TTS 초기화 실패 · TTS 초기화 시간 초과'), findsOneWidget);
      expect(find.text('기본 보이스'), findsOneWidget);
      expect(find.text('TTS 초기화 시간 초과'), findsOneWidget);
    });
  });
}
