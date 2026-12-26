import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:run3d/models/run_record.dart';
import 'package:run3d/screens/goal_share_screen.dart';
import 'package:run3d/services/goal_share_service.dart';

import 'helpers/fake_goal_share_backend.dart';
import 'helpers/test_runs.dart';

void _usePhoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    220,
    scrollable: find
        .descendant(
          of: find.byKey(const ValueKey('goal-share-list')),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
}

/// 위젯 테스트용 메모리 프로필 저장소 (실제 파일 I/O 없이 FakeAsync 안에서도 즉시 끝난다).
class MemoryGoalShareLocalStore extends GoalShareLocalStore {
  MemoryGoalShareLocalStore()
      : super(directoryProvider: () async => Directory.systemTemp);

  GoalShareProfile? _profile;

  @override
  Future<GoalShareProfile?> load() async => _profile;

  @override
  Future<void> save(GoalShareProfile profile) async {
    _profile = profile;
  }

  @override
  Future<GoalShareProfile> loadOrCreate() async {
    return _profile ??= GoalShareProfile(
      memberId: GoalShareLocalStore.generateMemberId(Random(7)),
      nickname: GoalShareLocalStore.defaultNickname(Random(11)),
    );
  }
}

void main() {
  final now = DateTime(2026, 12, 26, 15, 0); // 토요일
  late Directory tempDir;
  late FakeGoalShareBackend backend;
  late List<RunRecord> records;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('run3d_goal_share_widget_');
    backend = FakeGoalShareBackend();
    records = <RunRecord>[
      summaryRecord(id: 'w1', time: DateTime(2026, 12, 24, 6, 30), km: 5.0),
      summaryRecord(id: 'w2', time: DateTime(2026, 12, 26, 7, 0), km: 6.5),
      summaryRecord(id: 'm1', time: DateTime(2026, 12, 10, 7, 0), km: 10.0),
    ];
  });

  tearDown(() async {
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  GoalShareController buildController() {
    return GoalShareController(
      backend: backend,
      store: MemoryGoalShareLocalStore(),
      recordsProvider: () async => records,
      now: () => now,
    );
  }

  Widget wrap(GoalShareController controller) {
    return MaterialApp(
      theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
      home: GoalShareScreen(controller: controller, pollInterval: null),
    );
  }

  group('함께 달리기 (목표 공유) 화면', () {
    testWidgets('방 만들기 → 초대 코드 · 내 달성률 → 친구 응원 · 목표 수정 · 방 나가기', (tester) async {
      _usePhoneSize(tester);
      final controller = buildController();
      await tester.pumpWidget(wrap(controller));
      await tester.pumpAndSettle();

      // 1) 처음에는 방 만들기 / 코드로 참여 화면.
      expect(find.text('로그인 없이 함께 달려요'), findsOneWidget);
      expect(find.byKey(const ValueKey('goal-share-nickname')), findsOneWidget);
      expect(find.byKey(const ValueKey('goal-share-weekly')), findsOneWidget);
      expect(find.byKey(const ValueKey('goal-share-monthly')), findsOneWidget);
      expect(find.byKey(const ValueKey('goal-share-create')), findsOneWidget);
      // 새 익명 프로필의 기본 닉네임은 러너-XXXX (본명 없음).
      final defaultNick = controller.profile!.nickname;
      expect(defaultNick, startsWith('러너-'));
      expect(controller.profile!.weeklyGoalKm, 20);
      expect(controller.profile!.monthlyGoalKm, 80);

      // 2) 닉네임을 정하고 방 만들기.
      await tester.enterText(find.byKey(const ValueKey('goal-share-nickname')), '번개러너');
      await tester.ensureVisible(find.byKey(const ValueKey('goal-share-create')));
      await tester.tap(find.byKey(const ValueKey('goal-share-create')));
      await tester.pumpAndSettle();

      final code = controller.roomCode!;
      expect(GoalShareCode.isValid(code), isTrue);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('goal-share-room-code'))).data,
        code,
      );
      expect(
        find.text('함께 달리기'),
        findsWidgets,
      );
      // 내 주간 11.5/20 = 58%, 월간 21.5/80 = 27%.
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('goal-share-my-weekly-percent'))).data,
        '58%',
      );
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('goal-share-my-monthly-percent'))).data,
        '27%',
      );
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('goal-share-my-summary'))).data,
        contains('이번 주 2회 · 이번 달 3회'),
      );
      expect(find.textContaining('아직 친구가 없어요'), findsOneWidget);
      expect(controller.notice, contains(code));

      // 3) 친구가 같은 방에 참여했다고 가정 → 새로고침하면 친구 카드가 보인다.
      backend.seedFriend(
        code,
        'friend-1',
        nickname: '아침러너',
        weeklyKm: 15,
        weeklyGoalKm: 20,
        monthlyKm: 60,
        monthlyGoalKm: 80,
        weeklyRunCount: 3,
        monthlyRunCount: 8,
        lastRunAt: DateTime(2026, 12, 25, 7, 10),
        lastRunKm: 5.1,
      );
      await tester.tap(find.byKey(const ValueKey('goal-share-refresh')));
      await tester.pumpAndSettle();

      expect(find.text('함께 달리는 친구 (1)'), findsOneWidget);
      await _scrollTo(tester, find.byKey(const ValueKey('goal-share-member-friend-1')));
      expect(find.text('아침러너'), findsOneWidget);
      expect(find.textContaining('75%'), findsWidgets);
      expect(find.textContaining('누적 월 60.0 km · 이번 달 8회'), findsOneWidget);
      expect(find.textContaining('어제 07:10 · 5.1km 완주'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('goal-share-cheer-count-friend-1'))).data,
        '응원 0',
      );

      // 4) 👏 응원하기 → 카운터 +1.
      await tester.tap(find.byKey(const ValueKey('goal-share-cheer-friend-1')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('goal-share-cheer-count-friend-1'))).data,
        '응원 1',
      );
      expect(controller.notice, contains('아침러너님에게 응원을 보냈어요'));

      // 5) 목표 수정: 주간 30km → 달성률 38%.
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('goal-share-edit-goals')),
        -220,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('goal-share-list')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('goal-share-edit-goals')));
      await tester.pumpAndSettle();
      expect(find.text('내 목표 설정'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('goal-share-dialog-weekly')), '30');
      await tester.tap(find.byKey(const ValueKey('goal-share-dialog-save')));
      await tester.pumpAndSettle();
      expect(controller.profile!.weeklyGoalKm, 30);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('goal-share-my-weekly-percent'))).data,
        '38%',
      );

      // 6) 방 나가기 → 확인 → 다시 방 만들기 화면.
      await _scrollTo(tester, find.byKey(const ValueKey('goal-share-leave')));
      await tester.tap(find.byKey(const ValueKey('goal-share-leave')));
      await tester.pumpAndSettle();
      expect(find.text('방에서 나갈까요?'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('goal-share-leave-confirm')));
      await tester.pumpAndSettle();
      expect(controller.hasRoom, isFalse);
      expect(find.byKey(const ValueKey('goal-share-create')), findsOneWidget);
      expect(find.byKey(const ValueKey('goal-share-room-code')), findsNothing);
    });

    testWidgets('방 코드로 참여: 잘못된 코드는 오류, 맞는 코드는 방 화면으로 들어간다', (tester) async {
      _usePhoneSize(tester);
      backend.seedFriend(
        'RUN-AB12',
        'friend-1',
        nickname: '아침러너',
        weeklyKm: 10,
        weeklyGoalKm: 20,
        monthlyKm: 40,
        monthlyGoalKm: 80,
        weeklyRunCount: 2,
        monthlyRunCount: 5,
        lastRunAt: DateTime(2026, 12, 26, 6, 40),
        lastRunKm: 5.0,
      );
      final controller = buildController();
      await tester.pumpWidget(wrap(controller));
      await tester.pumpAndSettle();

      // 잘못된 코드.
      await tester.enterText(find.byKey(const ValueKey('goal-share-code')), 'zz');
      await tester.ensureVisible(find.byKey(const ValueKey('goal-share-join')));
      await tester.tap(find.byKey(const ValueKey('goal-share-join')));
      await tester.pumpAndSettle();
      expect(controller.hasRoom, isFalse);
      expect(find.textContaining('RUN-XXXX 형식이에요'), findsOneWidget);

      // 맞는 코드 (소문자 · 접두사 없이 입력해도 정규화).
      await tester.enterText(find.byKey(const ValueKey('goal-share-code')), 'ab12');
      await tester.tap(find.byKey(const ValueKey('goal-share-join')));
      await tester.pumpAndSettle();
      expect(controller.roomCode, 'RUN-AB12');
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('goal-share-room-code'))).data,
        'RUN-AB12',
      );
      expect(controller.friends.single.nickname, '아침러너');
      expect(find.textContaining('방에 참여했어요'), findsOneWidget);
      await _scrollTo(tester, find.byKey(const ValueKey('goal-share-member-friend-1')));
      expect(find.textContaining('오늘 06:40 · 5.0km 완주'), findsOneWidget);
    });

    testWidgets('새로고침 중 서버 오류면 오류 배너를 보여 준다', (tester) async {
      _usePhoneSize(tester);
      final controller = buildController();
      await tester.pumpWidget(wrap(controller));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('goal-share-create')));
      await tester.tap(find.byKey(const ValueKey('goal-share-create')));
      await tester.pumpAndSettle();

      backend.failOn = 'fetchRoom';
      backend.failMessage = '인터넷에 연결되어 있지 않아요. 연결을 확인해 주세요.';
      await tester.tap(find.byKey(const ValueKey('goal-share-refresh')));
      await tester.pumpAndSettle();
      expect(find.textContaining('인터넷에 연결되어 있지 않아요'), findsOneWidget);
    });
  });
}
