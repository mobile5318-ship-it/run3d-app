import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:run3d/services/gps_status.dart';
import 'package:run3d/services/run_coach.dart';
import 'package:run3d/services/run_progress.dart';
import 'package:run3d/services/start_countdown.dart';
import 'package:run3d/services/tts_service.dart';
import 'package:run3d/widgets/countdown_overlay.dart';
import 'package:run3d/widgets/goal_progress_card.dart';
import 'package:run3d/widgets/live_start_screen.dart';

Widget _host(Widget child) {
  return MaterialApp(
    theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
    home: Scaffold(body: SafeArea(child: child)),
  );
}

void _usePhoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

class _StartScreenHarness extends StatefulWidget {
  final GpsStatus gpsStatus;
  final TtsStatus ttsStatus;
  final bool busy;
  final bool ttsBusy;

  const _StartScreenHarness({
    this.gpsStatus = const GpsStatus(
      serviceEnabled: true,
      permissionGranted: true,
      accuracyMeters: 8,
    ),
    this.ttsStatus = const TtsStatus(
      ready: true,
      korean: true,
      state: 'READY',
      engine: 'Samsung TTS',
    ),
    this.busy = false,
    this.ttsBusy = false,
  });

  @override
  State<_StartScreenHarness> createState() => _StartScreenHarnessState();
}

class _StartScreenHarnessState extends State<_StartScreenHarness> {
  RunGoal goal = const RunGoal();
  bool goalEnabled = true;
  bool voiceEnabled = true;
  int goalChanges = 0;
  int goalToggles = 0;
  int voiceToggles = 0;
  int voiceTests = 0;
  int gpsTaps = 0;
  int starts = 0;

  @override
  Widget build(BuildContext context) {
    return _host(
      LiveStartScreen(
        goal: goal,
        goalEnabled: goalEnabled,
        voiceEnabled: voiceEnabled,
        gpsStatus: widget.gpsStatus,
        ttsStatus: widget.ttsStatus,
        ttsBusy: widget.ttsBusy,
        busy: widget.busy,
        onGoalChanged: (g) => setState(() {
          goalChanges++;
          goal = g;
        }),
        onGoalEnabledChanged: (enabled) => setState(() {
          goalToggles++;
          goalEnabled = enabled;
        }),
        onVoiceEnabledChanged: (enabled) => setState(() {
          voiceToggles++;
          voiceEnabled = enabled;
        }),
        onTestVoice: () => setState(() => voiceTests++),
        onGpsTap: () => setState(() => gpsTaps++),
        onStart: () => setState(() => starts++),
        onPickGpx: () {},
        onHealthConnect: () {},
        onLoadSample: () {},
      ),
    );
  }
}

void main() {
  group('시작 화면 (나이키 런 스타일)', () {
    testWidgets('목표 거리·시간 · GPS 상태 · TTS 배지 · START 버튼을 보여 준다', (tester) async {
      _usePhoneSize(tester);
      await tester.pumpWidget(const _StartScreenHarness());

      expect(find.text('오늘의 러닝'), findsOneWidget);
      expect(find.text('목표 거리'), findsOneWidget);
      expect(find.text('목표 시간'), findsOneWidget);
      expect(find.text('5.0'), findsOneWidget);
      expect(find.text('30'), findsOneWidget);
      expect(find.text('목표 페이스 6:00 /km'), findsOneWidget);
      expect(find.text('GPS 연결됨 (정확도 8m)'), findsOneWidget);
      expect(find.text('TTS 준비됨 · Samsung TTS · 한국어'), findsOneWidget);
      expect(find.text('START'), findsOneWidget);
      expect(find.text('GPX 불러오기'), findsOneWidget);
      expect(find.text('헬스 커넥트'), findsOneWidget);
      expect(find.text('샘플 보기'), findsOneWidget);
    });

    testWidgets('목표 거리 · 시간 스테퍼가 ±0.5km / ±1분 조정 콜백을 부른다', (tester) async {
      _usePhoneSize(tester);
      await tester.pumpWidget(const _StartScreenHarness());
      final harness = tester
          .state<_StartScreenHarnessState>(find.byType(_StartScreenHarness));

      await tester.tap(find.byKey(const ValueKey('goal-km-plus')));
      await tester.pump();
      expect(harness.goal.targetKm, 5.5);
      expect(harness.goalChanges, 1);

      await tester.tap(find.byKey(const ValueKey('goal-km-minus')));
      await tester.pump();
      expect(harness.goal.targetKm, 5.0);

      await tester.tap(find.byKey(const ValueKey('goal-minutes-minus')));
      await tester.pump();
      expect(harness.goal.targetMinutes, 29.0);

      await tester.tap(find.byKey(const ValueKey('goal-minutes-plus')));
      await tester.pump();
      expect(harness.goal.targetMinutes, 30.0);
      expect(harness.goalChanges, 4);
    });

    testWidgets('목표 코칭을 끄면 스테퍼가 잠기고 자유 러닝 문구로 바뀐다', (tester) async {
      _usePhoneSize(tester);
      await tester.pumpWidget(const _StartScreenHarness());
      final harness = tester
          .state<_StartScreenHarnessState>(find.byType(_StartScreenHarness));

      await tester.tap(find.byKey(const ValueKey('goal-toggle')));
      await tester.pump();
      expect(harness.goalToggles, 1);
      expect(harness.goalEnabled, false);

      expect(find.text('목표 코칭 OFF'), findsOneWidget);
      expect(find.text('목표 꺼짐 · 자유롭게 달리기'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('goal-km-plus')));
      await tester.pump();
      expect(harness.goalChanges, 0); // 꺼져 있을 때는 조절되지 않는다.
    });

    testWidgets('음성 토글 · 테스트 · START · GPS 카드 탭이 각 콜백을 부른다', (tester) async {
      _usePhoneSize(tester);
      await tester.pumpWidget(const _StartScreenHarness());
      final harness = tester
          .state<_StartScreenHarnessState>(find.byType(_StartScreenHarness));

      await tester.tap(find.byKey(const ValueKey('voice-toggle')));
      await tester.pump();
      expect(harness.voiceToggles, 1);
      expect(harness.voiceEnabled, false);

      await tester.tap(find.byKey(const ValueKey('voice-test-button')));
      await tester.pump();
      expect(harness.voiceTests, 1);

      await tester.tap(find.byKey(const ValueKey('gps-status-card')));
      await tester.pump();
      expect(harness.gpsTaps, 1);

      await tester.ensureVisible(find.byKey(const ValueKey('start-button')));
      await tester.tap(find.byKey(const ValueKey('start-button')));
      await tester.pump();
      expect(harness.starts, 1);
    });

    testWidgets('GPS 수신 중 → 연결됨, 위치 권한 필요, TTS 실패 배지를 상황에 맞게 보여 준다',
        (tester) async {
      _usePhoneSize(tester);
      await tester.pumpWidget(
        const _StartScreenHarness(
          gpsStatus: GpsStatus(serviceEnabled: true, permissionGranted: true),
          ttsStatus:
              TtsStatus(ready: false, korean: false, state: 'INITIALIZING'),
        ),
      );
      expect(find.text('GPS 수신 중...'), findsOneWidget);
      expect(find.text('야외에서 GPS 신호를 받는 중이에요'), findsOneWidget);
      expect(find.text('TTS 준비 중...'), findsOneWidget);

      await tester.pumpWidget(
        const _StartScreenHarness(
          gpsStatus: GpsStatus(serviceEnabled: true, permissionGranted: false),
          ttsStatus: TtsStatus(
            ready: false,
            korean: false,
            state: 'FAILED',
            lastError: '엔진 초기화 실패 (기기 기본 엔진, code=-1)',
          ),
        ),
      );
      expect(find.text('위치 권한이 필요해요'), findsOneWidget);
      expect(find.text('탭하여 위치 권한 허용'), findsOneWidget);
      expect(
        find.text('TTS 초기화 실패 · 엔진 초기화 실패 (기기 기본 엔진, code=-1)'),
        findsOneWidget,
      );
    });

    testWidgets('busy 이면 START 가 비활성화되고 스피너를 보여 준다', (tester) async {
      _usePhoneSize(tester);
      await tester.pumpWidget(
        const _StartScreenHarness(busy: true, ttsBusy: true),
      );
      final harness = tester
          .state<_StartScreenHarnessState>(find.byType(_StartScreenHarness));

      await tester.ensureVisible(find.byKey(const ValueKey('start-button')));
      await tester.tap(find.byKey(const ValueKey('start-button')));
      await tester.pump();
      expect(harness.starts, 0);
      expect(find.byKey(const ValueKey('start-button')).evaluate().length, 1);
      expect(find.text('START'), findsNothing);
      expect(find.text('확인 중'), findsOneWidget);
    });
  });

  group('카운트다운 오버레이', () {
    testWidgets('3 → 2 → 1 → 달리기를 시작합니다 로 바뀌고 목표 요약을 보여 준다', (tester) async {
      _usePhoneSize(tester);
      final countdown = StartCountdown();
      const goal = RunGoal(targetKm: 5.0, targetMinutes: 30.0);

      await tester.pumpWidget(
        _host(CountdownOverlay(step: countdown.current, goal: goal)),
      );
      expect(find.text('3'), findsOneWidget);
      expect(find.text('목표 5.0 km · 30분'), findsOneWidget);
      expect(find.text('곧 달리기를 시작합니다'), findsOneWidget);

      countdown.advance();
      await tester.pumpWidget(
        _host(CountdownOverlay(step: countdown.current, goal: goal)),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('2'), findsOneWidget);

      countdown.advance();
      countdown.advance();
      await tester.pumpWidget(
        _host(CountdownOverlay(step: countdown.current, goal: goal)),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('달리기를 시작합니다'), findsOneWidget);
      expect(find.text('카운트다운이 끝나면 바로 달리기를 시작합니다'), findsOneWidget);
    });

    testWidgets('step 이 null 이면 아무것도 그리지 않는다', (tester) async {
      await tester.pumpWidget(_host(const CountdownOverlay(step: null)));
      expect(find.text('3'), findsNothing);
    });
  });

  group('목표 대비 현황 카드', () {
    testWidgets('진행 문구 · 남은 거리/시간 · 1km 구간 칩을 보여 준다', (tester) async {
      _usePhoneSize(tester);
      final progress = GoalProgress.compute(
        goal: const RunGoal(targetKm: 5.0, targetMinutes: 30.0),
        goalEnabled: true,
        distanceMeters: 2100,
        elapsedSeconds: 720,
      );
      const splits = [
        KmSplit(km: 1, splitSeconds: 372, elapsedSeconds: 372),
        KmSplit(km: 2, splitSeconds: 348, elapsedSeconds: 720),
      ];
      await tester.pumpWidget(
        _host(
          GoalProgressCard(
            progress: progress,
            splits: splits,
            voiceEnabled: true,
            lastAnnouncement: '2킬로미터 통과.',
            onVoiceEnabledChanged: (_) {},
          ),
        ),
      );

      expect(find.text('목표 5.0 km 중 2.10 km'), findsOneWidget);
      expect(find.text('남은 거리 2.90 km · 남은 시간 18:00'), findsOneWidget);
      expect(find.text('1 km · 6:12'), findsOneWidget);
      expect(find.text('2 km · 5:48'), findsOneWidget);
      expect(find.text('최근 안내: 2킬로미터 통과.'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
    });

    testWidgets('1km 기록이 없으면 대기 문구를 보여 주고 음성 토글이 콜백을 부른다', (tester) async {
      _usePhoneSize(tester);
      var toggled = false;
      final progress = GoalProgress.compute(
        goal: const RunGoal(),
        goalEnabled: false,
        distanceMeters: 0,
        elapsedSeconds: 0,
      );
      await tester.pumpWidget(
        _host(
          GoalProgressCard(
            progress: progress,
            splits: const [],
            voiceEnabled: true,
            onVoiceEnabledChanged: (enabled) => toggled = !enabled,
          ),
        ),
      );

      expect(find.text('자유 러닝 · 0.00 km'), findsOneWidget);
      expect(find.text('1km 통과 기록을 기다리는 중...'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);

      await tester.tap(find.byKey(const ValueKey('live-voice-toggle')));
      await tester.pump();
      expect(toggled, true);
    });
  });
}
