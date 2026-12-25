import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:run3d/models/run_challenge.dart';
import 'package:run3d/screens/challenge_screen.dart';
import 'package:run3d/services/challenge_repository.dart';
import 'package:run3d/services/run_history_repository.dart';
import 'package:run3d/widgets/stamp_earned_dialog.dart';

import 'helpers/test_runs.dart';

void _usePhoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  final now = DateTime(2026, 12, 25, 15, 0); // 금요일
  late Directory tempDir;
  late RunHistoryRepository history;
  late ChallengeRepository challenges;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('run3d_challenge_widget_');
    history = RunHistoryRepository(
      directoryProvider: () async => tempDir,
      writer: (file, content) async {},
    );
    challenges = ChallengeRepository(
      directoryProvider: () async => tempDir,
      writer: (file, content) async {},
    );
    await history.load();
    await challenges.load();
    // 이번 주 수요일 6km · 30분.
    await history.addRun(
      makeRunData(
        start: DateTime(2026, 12, 23, 18, 0),
        km: 6.0,
        seconds: 1800,
      ),
    );
  });

  tearDown(() async {
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  Widget wrap(Widget child) {
    return MaterialApp(
      theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
      home: child,
    );
  }

  group('챌린지 화면 (진행률 · 스탬프함 · 스탬프 획득 연출)', () {
    testWidgets('주간/월간/퀘스트 챌린지 진행률과 남은 거리·남은 일수를 보여 주고 스탬프를 지급한다',
        (tester) async {
      _usePhoneSize(tester);
      await tester.pumpWidget(
        wrap(
          ChallengeScreen(
            history: history,
            challenges: challenges,
            now: () => now,
            celebrateNewStamps: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 기간별 챌린지 카드.
      for (final id in [
        'weekly_5k',
        'weekly_10k',
        'weekly_15k',
        'monthly_25k',
        'monthly_30k',
        'monthly_100k',
        'first_run',
        'streak_3',
        'streak_7',
      ]) {
        await tester.scrollUntilVisible(
          find.byKey(ValueKey('challenge-$id')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.byKey(ValueKey('challenge-$id')), findsOneWidget);
      }

      // 주간 5K: 6km 달성 → 목표 달성 · 스탬프 획득.
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('challenge-weekly_5k')),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('challenge-status-weekly_5k')))
            .data,
        '목표 달성 · 스탬프 획득',
      );
      // 주간 10K: 4.0km 남음 · 2일 남음, 진행률 60%.
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('challenge-status-weekly_10k')))
            .data,
        '4.0km 남음 · 2일 남음',
      );
      final w10Bar = tester.widget<LinearProgressIndicator>(
        find.byKey(const ValueKey('challenge-progress-weekly_10k')),
      );
      expect(w10Bar.value, closeTo(0.6, 0.001));

      // 월간 25K: 19.0km 남음 · 6일 남음.
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('challenge-monthly_25k')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        tester
            .widget<Text>(
                find.byKey(const ValueKey('challenge-status-monthly_25k')))
            .data,
        '19km 남음 · 6일 남음',
      );

      // 퀘스트: 첫 러닝 달성, 3일 연속은 2일 더.
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('challenge-streak_3')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('challenge-status-streak_3')))
            .data,
        '2일 더 이어가면 획득',
      );

      // 화면을 열 때 달성한 챌린지(주간 5K · 첫 러닝) 스탬프가 스탬프함에 저장됐다.
      expect(challenges.stamps.map((s) => s.id).toList(), [
        'weekly_5k@W20261221',
        'first_run@Q',
      ]);

      // 스탬프함으로 돌아가 개수 · 배지가 보인다.
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('stamp-count')),
        -400,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        tester.widget<Text>(find.descendant(
          of: find.byKey(const ValueKey('stamp-count')),
          matching: find.byType(Text),
        )).data,
        '2개',
      );
      expect(find.byKey(const ValueKey('stamp-weekly_5k@W20261221')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('stamp-first_run@Q')), findsOneWidget);

      // 참여하기 → 확인 팝업. '아니오'를 누르면 참여되지 않는다 (v1.7.0).
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('challenge-join-weekly_10k')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const ValueKey('challenge-join-weekly_10k')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('challenge-join-dialog')), findsOneWidget);
      expect(find.text('이 챌린지에 참여하시겠습니까?'), findsOneWidget);
      expect(find.text('아니오'), findsOneWidget);
      await tester.tap(find.text('아니오'));
      await tester.pumpAndSettle();
      expect(challenges.isJoined('weekly_10k@W20261221'), isFalse);
      expect(find.byKey(const ValueKey('challenge-join-dialog')), findsNothing);

      // 다시 참여하기 → '예'를 눌러야 참여 중으로 바뀌고 저장된다.
      await tester.tap(find.byKey(const ValueKey('challenge-join-weekly_10k')));
      await tester.pumpAndSettle();
      expect(find.text('이 챌린지에 참여하시겠습니까?'), findsOneWidget);
      await tester.tap(find.text('예'));
      await tester.pumpAndSettle();
      expect(
        challenges.isJoined('weekly_10k@W20261221'),
        isTrue,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('challenge-join-weekly_10k')),
          matching: find.text('참여 중'),
        ),
        findsOneWidget,
      );
      // 이미 참여 중인 버튼을 다시 누르면 참여 해제.
      await tester.tap(find.byKey(const ValueKey('challenge-join-weekly_10k')));
      await tester.pumpAndSettle();
      expect(challenges.isJoined('weekly_10k@W20261221'), isFalse);
    });

    testWidgets('참여하기를 누르지 않은 챌린지도 목표를 달성하면 자동 참여 · 스탬프 지급된다 (v1.7.0)',
        (tester) async {
      _usePhoneSize(tester);
      await tester.pumpWidget(
        wrap(
          ChallengeScreen(
            history: history,
            challenges: challenges,
            now: () => now,
            celebrateNewStamps: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 6km 기록으로 주간 5K · 첫 러닝이 자동 참여 + 스탬프 지급됐다.
      expect(challenges.isJoined('weekly_5k@W20261221'), isTrue);
      expect(challenges.isJoined('first_run@Q'), isTrue);
      expect(
        challenges.stamps.map((s) => s.id),
        containsAll(['weekly_5k@W20261221', 'first_run@Q']),
      );
      // 아직 달성하지 못한 챌린지는 참여 전 상태다.
      expect(challenges.isJoined('weekly_10k@W20261221'), isFalse);

      // 자동 참여된 챌린지 카드 버튼은 '참여 중'으로 보인다.
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('challenge-weekly_5k')),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('challenge-join-weekly_5k')),
          matching: find.text('참여 중'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('새로 달성한 챌린지가 있으면 "스탬프 획득!" 축하 연출을 띄운다', (tester) async {
      _usePhoneSize(tester);
      await tester.pumpWidget(
        wrap(
          ChallengeScreen(
            history: history,
            challenges: challenges,
            now: () => now,
          ),
        ),
      );
      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('stamp-earned-dialog')), findsOneWidget);
      expect(find.text('스탬프 획득!'), findsOneWidget);
      expect(find.text('챌린지 목표를 달성했어요'), findsOneWidget);
      // 스탬프 도장 문구 5K 와 첫발.
      expect(find.text('5K'), findsAtLeastNWidgets(1));
      expect(find.text('첫발'), findsAtLeastNWidgets(1));

      await tester.tap(find.byKey(const ValueKey('stamp-earned-ok')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('stamp-earned-dialog')), findsNothing);
      expect(challenges.stamps.length, 2);
    });

    testWidgets('스탬프 획득 다이얼로그 단독: 여러 스탬프와 확인 버튼', (tester) async {
      _usePhoneSize(tester);
      await tester.pumpWidget(
        wrap(
          Scaffold(
            body: StampEarnedDialog(
              stamps: [
                RunStamp(
                  id: 'weekly_10k@W20261221',
                  challengeId: 'weekly_10k',
                  badge: '10K',
                  title: '12월 주간 챌린지',
                  periodKey: 'W20261221',
                  earnedAt: now,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 800));
      expect(find.text('스탬프 획득!'), findsOneWidget);
      expect(find.text('10K'), findsOneWidget);
      expect(find.text('12월 주간 챌린지'), findsOneWidget);
    });
  });
}
