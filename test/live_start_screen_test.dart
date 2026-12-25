import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:run3d/services/gps_status.dart';
import 'package:run3d/services/run_coach.dart';
import 'package:run3d/services/run_progress.dart';
import 'package:run3d/services/start_countdown.dart';
import 'package:run3d/services/tts_service.dart';
import 'package:run3d/widgets/countdown_overlay.dart';
import 'package:run3d/widgets/free_run_card.dart';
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
  final bool initialGoalMode;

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
    this.initialGoalMode = true,
  });

  @override
  State<_StartScreenHarness> createState() => _StartScreenHarnessState();
}

class _StartScreenHarnessState extends State<_StartScreenHarness> {
  RunGoal goal = const RunGoal();
  late bool goalMode = widget.initialGoalMode;
  int goalChanges = 0;
  int modeChanges = 0;
  int gpsTaps = 0;
  int starts = 0;

  @override
  Widget build(BuildContext context) {
    return _host(
      LiveStartScreen(
        goal: goal,
        goalMode: goalMode,
        gpsStatus: widget.gpsStatus,
        ttsStatus: widget.ttsStatus,
        busy: widget.busy,
        map: const _FakeMap(),
        onGoalChanged: (g) => setState(() {
          goalChanges++;
          goal = g;
        }),
        onGoalModeChanged: (mode) => setState(() {
          modeChanges++;
          goalMode = mode;
        }),
        onGpsTap: () => setState(() => gpsTaps++),
        onStart: () => setState(() => starts++),
        onPickGpx: () {},
        onHealthConnect: () {},
        onLoadSample: () {},
      ),
    );
  }
}

class _FakeMap extends StatelessWidget {
  const _FakeMap();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      key: ValueKey('setup-map'),
      color: Color(0xFF0B0F14),
    );
  }
}

void main() {
  group('시작 화면 v1.5.0 (지도 · 모드 선택 · 음성 항상 켜짐)', () {
    testWidgets('지도 · 현재 위치 마커 · 두 가지 러닝 모드 · START 를 보여 준다', (tester) async {
      _usePhoneSize(tester);
      await tester.pumpWidget(const _StartScreenHarness());

      // 지도가 시작 화면에 표시되고, GPS가 잡히면 마커는 녹색(수신 완료) 상태다.
      expect(find.byKey(const ValueKey('setup-map')), findsOneWidget);
      expect(
        find.bySemanticsLabel('현재 위치 마커: GPS 수신 완료, 녹색'),
        findsOneWidget,
      );

      // 기존 "GPS 연결됨" 텍스트 카드는 없앴다.
      expect(find.textContaining('GPS 연결됨'), findsNothing);

      // 러닝 모드 두 가지를 버튼으로 선택한다.
      expect(find.text('러닝 모드'), findsOneWidget);
      expect(find.text('목표 설정'), findsOneWidget);
      expect(find.text('자유 러닝'), findsOneWidget);
      expect(find.byKey(const ValueKey('mode-goal')), findsOneWidget);
      expect(find.byKey(const ValueKey('mode-free')), findsOneWidget);

      // 기본은 목표 설정 모드다.
      expect(find.text('목표 거리'), findsOneWidget);
      expect(find.text('목표 시간'), findsOneWidget);
      expect(find.text('5.0'), findsOneWidget);
      expect(find.text('30'), findsOneWidget);
      expect(find.text('목표 페이스 6:00 /km'), findsOneWidget);

      // 음성 안내는 항상 켜져 있고, ON/OFF 토글과 테스트 버튼은 없다.
      expect(find.text('항상 켜짐'), findsOneWidget);
      expect(find.text('TTS 준비됨 · Samsung TTS · 한국어'), findsOneWidget);
      expect(find.byKey(const ValueKey('voice-toggle')), findsNothing);
      expect(find.byKey(const ValueKey('voice-test-button')), findsNothing);
      expect(find.text('테스트'), findsNothing);
      expect(find.text('음성 ON'), findsNothing);
      expect(find.text('음성 OFF'), findsNothing);

      expect(find.text('START'), findsOneWidget);
      expect(find.text('GPX 불러오기'), findsOneWidget);
      expect(find.text('헬스 커넥트'), findsOneWidget);
      expect(find.text('샘플 보기'), findsOneWidget);
    });

    testWidgets('GPS 수신 전에는 주황색 마커, 위치 권한이 없으면 회색 마커와 안내 칩을 보여 준다',
        (tester) async {
      _usePhoneSize(tester);

      // 수신 중 (권한·서비스는 준비됐지만 아직 fix 없음) → 주황색 마커, 안내 텍스트 없음.
      await tester.pumpWidget(
        const _StartScreenHarness(
          gpsStatus: GpsStatus(serviceEnabled: true, permissionGranted: true),
        ),
      );
      expect(
        find.bySemanticsLabel('현재 위치 마커: GPS 수신 중, 주황색'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('gps-map-hint')), findsNothing);
      expect(find.textContaining('GPS 수신 중'), findsNothing);

      // 위치 권한 없음 → 회색 마커 + 탭하면 권한을 요청하는 안내 칩.
      await tester.pumpWidget(
        const _StartScreenHarness(
          gpsStatus: GpsStatus(serviceEnabled: true, permissionGranted: false),
        ),
      );
      expect(
        find.bySemanticsLabel('현재 위치 마커: 위치 꺼짐, 회색'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('gps-map-hint')), findsOneWidget);
      expect(find.text('탭하여 위치 권한 허용'), findsOneWidget);

      final harness = tester
          .state<_StartScreenHarnessState>(find.byType(_StartScreenHarness));
      await tester.tap(find.byKey(const ValueKey('gps-map-hint')));
      await tester.pump();
      expect(harness.gpsTaps, 1);

      // 확인 중 → 스피너 칩.
      await tester.pumpWidget(
        const _StartScreenHarness(gpsStatus: GpsStatus(checking: true)),
      );
      expect(find.byKey(const ValueKey('gps-map-checking')), findsOneWidget);
      expect(find.text('GPS 확인 중...'), findsOneWidget);
      expect(
        find.bySemanticsLabel('현재 위치 마커: 위치 꺼짐, 회색'),
        findsOneWidget,
      );
    });

    testWidgets('자유 러닝 모드를 누르면 목표 입력이 사라지고 "바로 시작" 버튼으로 바뀐다', (tester) async {
      _usePhoneSize(tester);
      await tester.pumpWidget(const _StartScreenHarness());
      final harness = tester
          .state<_StartScreenHarnessState>(find.byType(_StartScreenHarness));

      await tester.tap(find.byKey(const ValueKey('mode-free')));
      await tester.pump();
      expect(harness.modeChanges, 1);
      expect(harness.goalMode, false);

      // 목표 스테퍼는 사라지고 자유 러닝 안내가 보인다.
      expect(find.text('목표 거리'), findsNothing);
      expect(find.byKey(const ValueKey('goal-km-plus')), findsNothing);
      expect(
        find.text('목표 없이 바로 달려요. 1km마다 이번 구간 페이스를 음성으로 알려드려요.'),
        findsOneWidget,
      );
      expect(find.text('바로 시작'), findsOneWidget);
      expect(find.text('START'), findsNothing);

      // 다시 목표 설정 모드로.
      await tester.tap(find.byKey(const ValueKey('mode-goal')));
      await tester.pump();
      expect(harness.goalMode, true);
      expect(find.text('목표 거리'), findsOneWidget);
      expect(find.text('START'), findsOneWidget);
    });

    testWidgets('목표 거리 · 시간 스테퍼가 ±0.5km / ±1분 조정 콜백을 부른다', (tester) async {
      _usePhoneSize(tester);
      await tester.pumpWidget(const _StartScreenHarness());
      final harness = tester
          .state<_StartScreenHarnessState>(find.byType(_StartScreenHarness));

      await tester.ensureVisible(find.byKey(const ValueKey('goal-km-plus')));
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

    testWidgets('START 를 누르면 onStart 를 부르고, busy 이면 비활성화된다', (tester) async {
      _usePhoneSize(tester);
      await tester.pumpWidget(const _StartScreenHarness());
      final harness = tester
          .state<_StartScreenHarnessState>(find.byType(_StartScreenHarness));

      await tester.ensureVisible(find.byKey(const ValueKey('start-button')));
      await tester.tap(find.byKey(const ValueKey('start-button')));
      await tester.pump();
      expect(harness.starts, 1);

      await tester.pumpWidget(const _StartScreenHarness(busy: true));
      final busyHarness = tester
          .state<_StartScreenHarnessState>(find.byType(_StartScreenHarness));
      await tester.ensureVisible(find.byKey(const ValueKey('start-button')));
      await tester.tap(find.byKey(const ValueKey('start-button')));
      await tester.pump();
      expect(busyHarness.starts, 1);
      expect(find.text('START'), findsNothing);
    });

    testWidgets('TTS 실패 배지와 자유 러닝 기본 모드를 상황에 맞게 보여 준다', (tester) async {
      _usePhoneSize(tester);
      await tester.pumpWidget(
        const _StartScreenHarness(
          initialGoalMode: false,
          ttsStatus: TtsStatus(
            ready: false,
            korean: false,
            state: 'FAILED',
            lastError: '엔진 초기화 실패 (기기 기본 엔진, code=-1)',
          ),
        ),
      );
      expect(
        find.text('TTS 초기화 실패 · 엔진 초기화 실패 (기기 기본 엔진, code=-1)'),
        findsOneWidget,
      );
      expect(find.text('바로 시작'), findsOneWidget);
      expect(find.text('목표 거리'), findsNothing);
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

    testWidgets('자유 러닝(goal 없음)이면 목표 요약을 숨긴다', (tester) async {
      _usePhoneSize(tester);
      final countdown = StartCountdown();
      await tester.pumpWidget(_host(CountdownOverlay(step: countdown.current)));
      expect(find.text('3'), findsOneWidget);
      expect(find.byKey(const ValueKey('countdown-goal')), findsNothing);
    });

    testWidgets('step 이 null 이면 아무것도 그리지 않는다', (tester) async {
      await tester.pumpWidget(_host(const CountdownOverlay(step: null)));
      expect(find.text('3'), findsNothing);
    });
  });

  group('목표 대비 현황 카드', () {
    testWidgets('진행 문구 · 남은 거리/시간 · 1km 구간 칩을 보여 주고 음성 토글은 없다', (tester) async {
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
            lastAnnouncement: '2킬로미터 통과.',
          ),
        ),
      );

      expect(find.text('목표 5.0 km 중 2.10 km'), findsOneWidget);
      expect(find.text('남은 거리 2.90 km · 남은 시간 18:00'), findsOneWidget);
      expect(find.text('1 km · 6:12'), findsOneWidget);
      expect(find.text('2 km · 5:48'), findsOneWidget);
      expect(find.text('최근 안내: 2킬로미터 통과.'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(find.byKey(const ValueKey('live-voice-toggle')), findsNothing);
      expect(find.text('음성 ON'), findsNothing);
    });

    testWidgets('1km 기록이 없으면 대기 문구를 보여 준다', (tester) async {
      _usePhoneSize(tester);
      final progress = GoalProgress.compute(
        goal: const RunGoal(),
        goalEnabled: true,
        distanceMeters: 0,
        elapsedSeconds: 0,
      );
      await tester.pumpWidget(
        _host(GoalProgressCard(progress: progress, splits: const [])),
      );

      expect(find.text('목표 5.0 km 중 0.00 km'), findsOneWidget);
      expect(find.text('1km 통과 기록을 기다리는 중...'), findsOneWidget);
    });
  });

  group('자유 러닝 HUD 카드', () {
    testWidgets('거리 · 경과 시간 · 평균 페이스 · 1km 구간 기록 칩을 깔끔하게 보여 준다', (tester) async {
      _usePhoneSize(tester);
      const splits = [
        KmSplit(km: 1, splitSeconds: 372, elapsedSeconds: 372),
        KmSplit(km: 2, splitSeconds: 348, elapsedSeconds: 720),
      ];
      await tester.pumpWidget(
        _host(
          const FreeRunCard(
            distanceMeters: 2100,
            elapsedSeconds: 720,
            splits: splits,
            lastAnnouncement: '2킬로미터 통과, 이번 구간 페이스는 5분 48초입니다.',
          ),
        ),
      );

      expect(find.byKey(const ValueKey('free-run-card')), findsOneWidget);
      expect(find.text('자유 러닝'), findsOneWidget);
      expect(find.text('목표 없이 달리는 중'), findsOneWidget);
      expect(find.text('2.10'), findsOneWidget);
      expect(find.text('12:00'), findsOneWidget);
      expect(find.text('5:43'), findsOneWidget); // 720초 / 2.1km = 342.9초/km
      expect(find.text('1 km · 6:12'), findsOneWidget);
      expect(find.text('2 km · 5:48'), findsOneWidget);
      expect(
        find.text('최근 안내: 2킬로미터 통과, 이번 구간 페이스는 5분 48초입니다.'),
        findsOneWidget,
      );
      // 목표 진행 막대 · 음성 토글은 없다.
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.byKey(const ValueKey('live-voice-toggle')), findsNothing);
    });

    testWidgets('거리가 짧으면 평균 페이스는 -- 이고 1km 기록 대기 문구를 보여 준다', (tester) async {
      _usePhoneSize(tester);
      await tester.pumpWidget(
        _host(
          const FreeRunCard(
            distanceMeters: 20,
            elapsedSeconds: 5,
            splits: [],
          ),
        ),
      );
      expect(find.text('0.02'), findsOneWidget);
      expect(find.text('--'), findsOneWidget);
      expect(find.text('1km 통과 기록을 기다리는 중...'), findsOneWidget);
    });
  });
}
