import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:run3d/models/run_record.dart';
import 'package:run3d/services/goal_share_service.dart';

import 'helpers/fake_goal_share_backend.dart';
import 'helpers/test_runs.dart';

void main() {
  group('방 코드 (GoalShareCode)', () {
    test('RUN- + 헷갈리지 않는 알파벳 4글자를 만든다', () {
      final code = GoalShareCode.generate();
      expect(RegExp(r'^RUN-[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{4}$').hasMatch(code), isTrue);
      expect(GoalShareCode.isValid(code), isTrue);
      expect(code.contains('I'), isFalse);
      expect(code.contains('O'), isFalse);
      expect(code.contains('0'), isFalse);
      expect(code.contains('1'), isFalse);
      // 여러 번 만들어도 매번 형식이 맞는다.
      for (var i = 0; i < 20; i++) {
        expect(GoalShareCode.isValid(GoalShareCode.generate()), isTrue);
      }
    });

    test('입력 코드를 RUN-XXXX 로 정규화한다', () {
      expect(GoalShareCode.normalize('RUN-AB12'), 'RUN-AB12');
      expect(GoalShareCode.normalize('run-ab12'), 'RUN-AB12');
      expect(GoalShareCode.normalize('AB12'), 'RUN-AB12');
      expect(GoalShareCode.normalize('RUN AB12'), 'RUN-AB12');
      expect(GoalShareCode.normalize('runab12'), 'RUN-AB12');
      expect(GoalShareCode.normalize('  run-ab12  '), 'RUN-AB12');
    });

    test('형식이 틀리면 null', () {
      expect(GoalShareCode.normalize(''), isNull);
      expect(GoalShareCode.normalize('RUN'), isNull);
      expect(GoalShareCode.normalize('RUN-AB1'), isNull);
      expect(GoalShareCode.normalize('RUN-AB123'), isNull);
      expect(GoalShareCode.normalize('RUN-AB!@'), isNull);
      expect(GoalShareCode.normalize('방코드'), isNull);
      expect(GoalShareCode.isValid('RUN-AB12'), isTrue);
      expect(GoalShareCode.isValid('run-ab12'), isFalse);
    });
  });

  group('주간 · 월간 통계 (GoalShareStats)', () {
    test('이번 주(월요일 시작)와 이번 달 누적 거리 · 횟수 · 최근 완주를 계산한다', () {
      final now = DateTime(2026, 12, 23, 18, 30); // 수요일
      final records = <RunRecord>[
        summaryRecord(id: 'a', time: DateTime(2026, 11, 30, 7), km: 4), // 지난달
        summaryRecord(id: 'b', time: DateTime(2026, 12, 2, 7), km: 10), // 이번 달
        summaryRecord(id: 'c', time: DateTime(2026, 12, 20, 8), km: 3), // 일요일 = 지난주
        summaryRecord(id: 'd', time: DateTime(2026, 12, 21, 7), km: 5), // 월요일 = 이번 주
        summaryRecord(id: 'e', time: DateTime(2026, 12, 23, 18), km: 6), // 오늘
      ];

      final stats = GoalShareStats.fromRecords(records, now: now);
      expect(stats.weeklyKm, closeTo(11.0, 1e-9));
      expect(stats.weeklyRunCount, 2);
      expect(stats.monthlyKm, closeTo(24.0, 1e-9)); // 10 + 3 + 5 + 6
      expect(stats.monthlyRunCount, 4);
      expect(stats.lastRunAt, DateTime(2026, 12, 23, 18));
      expect(stats.lastRunKm, closeTo(6.0, 1e-9));
    });

    test('기록이 없으면 0 이고 최근 완주는 null', () {
      final stats = GoalShareStats.fromRecords([], now: DateTime(2026, 12, 26));
      expect(stats.weeklyKm, 0);
      expect(stats.monthlyKm, 0);
      expect(stats.weeklyRunCount, 0);
      expect(stats.monthlyRunCount, 0);
      expect(stats.lastRunAt, isNull);
    });
  });

  group('멤버 · 방 모델', () {
    test('달성률 · 프로그레스 계산과 목표 달성 표시', () {
      const member = GoalShareMember(
        memberId: 'm1',
        nickname: '러너-A',
        weeklyGoalKm: 20,
        monthlyGoalKm: 80,
        weeklyKm: 15,
        monthlyKm: 100,
      );
      expect(member.weeklyPercent, closeTo(75, 1e-9));
      expect(member.weeklyProgress, closeTo(0.75, 1e-9));
      expect(member.weeklyGoalDone, isFalse);
      expect(member.monthlyPercent, closeTo(125, 1e-9));
      expect(member.monthlyProgress, 1.0); // 100% 를 넘어도 막대는 1.0
      expect(member.monthlyGoalDone, isTrue);

      const noGoal = GoalShareMember(
        memberId: 'm2',
        nickname: '러너-B',
        weeklyGoalKm: 0,
        monthlyGoalKm: 0,
        weeklyKm: 5,
      );
      expect(noGoal.weeklyPercent, 0);
      expect(noGoal.weeklyProgress, 0);
      expect(noGoal.weeklyGoalDone, isFalse);
    });

    test('toSyncJson 에는 cheerCount 를 넣지 않는다 (다른 사람이 누른 응원 수 보존)', () {
      final member = GoalShareMember(
        memberId: 'm1',
        nickname: '러너-A',
        weeklyGoalKm: 20,
        monthlyGoalKm: 80,
        weeklyKm: 12.3456,
        monthlyKm: 30.1111,
        weeklyRunCount: 2,
        monthlyRunCount: 5,
        lastRunAt: DateTime.utc(2026, 12, 26, 6, 12),
        lastRunKm: 5.111,
        cheerCount: 7,
        updatedAt: DateTime.utc(2026, 12, 26, 7),
      );
      final json = member.toSyncJson();
      expect(json.containsKey('cheerCount'), isFalse);
      expect(json['memberId'], 'm1');
      expect(json['nickname'], '러너-A');
      expect(json['weeklyKm'], 12.346);
      expect(json['monthlyKm'], 30.111);
      expect(json['weeklyRunCount'], 2);
      expect(json['monthlyRunCount'], 5);
      expect(json['lastRunAt'], '2026-12-26T06:12:00.000Z');
      expect(json['updatedAt'], '2026-12-26T07:00:00.000Z');

      final restored = GoalShareMember.fromJson('m1', json);
      expect(restored.nickname, '러너-A');
      expect(restored.weeklyGoalKm, 20);
      expect(restored.monthlyGoalKm, 80);
      expect(restored.weeklyKm, closeTo(12.346, 1e-9));
      expect(restored.cheerCount, 0); // PATCH 페이로드에는 없으므로 기본 0
      expect(restored.lastRunAt?.toUtc(), DateTime.utc(2026, 12, 26, 6, 12));
    });

    test('fromJson 은 빠진 필드를 기본값으로 채운다', () {
      final member = GoalShareMember.fromJson('m9', {'weeklyKm': 3});
      expect(member.nickname, '러너');
      expect(member.weeklyGoalKm, 20);
      expect(member.monthlyGoalKm, 80);
      expect(member.weeklyKm, 3);
      expect(member.monthlyKm, 0);
      expect(member.cheerCount, 0);
    });

    test('방을 읽으면 주간 달성률 높은 순으로 정렬한다', () {
      final room = GoalShareRoom.fromJson('RUN-AB12', {
        'code': 'RUN-AB12',
        'createdAt': '2026-12-26T07:00:00.000Z',
        'members': {
          'a': {'nickname': '느림', 'weeklyGoalKm': 20, 'weeklyKm': 5},
          'b': {'nickname': '빠름', 'weeklyGoalKm': 20, 'weeklyKm': 18},
          'c': {'nickname': '중간', 'weeklyGoalKm': 20, 'weeklyKm': 10},
        },
      });
      expect(room, isNotNull);
      expect(room!.members.map((m) => m.nickname).toList(), ['빠름', '중간', '느림']);
      expect(room.createdAt?.toUtc(), DateTime.utc(2026, 12, 26, 7));
      expect(GoalShareRoom.fromJson('RUN-AB12', null), isNull);
    });
  });

  group('표시 문구 (GoalShareFormat)', () {
    test('목표 · 달성률 · 최근 완주 · 초대 문구', () {
      final now = DateTime(2026, 12, 26, 20, 0);
      expect(GoalShareFormat.goal(20.0), '20');
      expect(GoalShareFormat.goal(12.5), '12.5');
      expect(GoalShareFormat.percent(62.4), '62%');
      expect(
        GoalShareFormat.recentActivity(DateTime(2026, 12, 26, 6, 12), now, km: 5.2),
        '오늘 06:12 · 5.2km 완주',
      );
      expect(
        GoalShareFormat.recentActivity(DateTime(2026, 12, 25, 20, 5), now),
        '어제 20:05 완주',
      );
      expect(
        GoalShareFormat.recentActivity(DateTime(2026, 12, 20, 7, 30), now),
        '12월 20일 07:30 완주',
      );
      expect(GoalShareFormat.recentActivity(null, now), '아직 러닝 기록이 없어요');
      expect(
        GoalShareFormat.clock(DateTime(2026, 12, 26, 7, 5, 9)),
        '07:05:09',
      );
      final invite = GoalShareFormat.inviteText('RUN-AB12', '러너-7KQ2');
      expect(invite, contains('RUN-AB12'));
      expect(invite, contains('러너-7KQ2'));
      expect(invite, contains('함께 달리기'));
    });
  });

  group('로컬 프로필 저장 (GoalShareLocalStore)', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('run3d_goal_share_store_');
    });

    tearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    test('처음에는 익명 프로필을 만들고, 두 번째부터는 같은 memberId 를 재사용한다', () async {
      final store = GoalShareLocalStore(directoryProvider: () async => tempDir);
      final first = await store.loadOrCreate();
      expect(first.memberId, hasLength(32));
      expect(RegExp(r'^[0-9a-f]{32}$').hasMatch(first.memberId), isTrue);
      expect(first.nickname, startsWith('러너-'));
      expect(first.weeklyGoalKm, 20);
      expect(first.monthlyGoalKm, 80);
      expect(first.hasRoom, isFalse);
      // 기본 닉네임은 러너-XXXX 형식의 익명 이름이다.
      expect(RegExp(r'^러너-[A-Z0-9]{4}$').hasMatch(first.nickname), isTrue);

      final second = await GoalShareLocalStore(directoryProvider: () async => tempDir).loadOrCreate();
      expect(second.memberId, first.memberId);
      expect(second.nickname, first.nickname);
    });

    test('저장한 프로필(방 코드 · 목표)을 그대로 읽는다', () async {
      final store = GoalShareLocalStore(directoryProvider: () async => tempDir);
      final created = await store.loadOrCreate();
      final saved = created.copyWith(
        nickname: '번개러너',
        weeklyGoalKm: 25,
        monthlyGoalKm: 100,
        roomCode: 'RUN-AB12',
        joinedAt: DateTime.utc(2026, 12, 26, 7),
      );
      await store.save(saved);

      final loaded = await GoalShareLocalStore(directoryProvider: () async => tempDir).load();
      expect(loaded, isNotNull);
      expect(loaded!.memberId, created.memberId);
      expect(loaded.nickname, '번개러너');
      expect(loaded.weeklyGoalKm, 25);
      expect(loaded.monthlyGoalKm, 100);
      expect(loaded.roomCode, 'RUN-AB12');
      expect(loaded.hasRoom, isTrue);
    });
  });

  group('목표 공유 컨트롤러 (GoalShareController)', () {
    final now = DateTime(2026, 12, 26, 15, 0); // 토요일
    late Directory tempDir;
    late FakeGoalShareBackend backend;
    late List<RunRecord> records;

    GoalShareController buildController() {
      return GoalShareController(
        backend: backend,
        store: GoalShareLocalStore(directoryProvider: () async => tempDir),
        recordsProvider: () async => records,
        now: () => now,
      );
    }

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('run3d_goal_share_ctrl_');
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

    test('loadLocal → 방 만들기 → 내 통계가 방에 동기화되고 멤버 목록이 보인다', () async {
      final controller = buildController();
      await controller.loadLocal();
      expect(controller.loaded, isTrue);
      expect(controller.profile, isNotNull);
      expect(controller.hasRoom, isFalse);

      final ok = await controller.createRoom(
        nickname: '번개러너',
        weeklyGoalKm: 20,
        monthlyGoalKm: 80,
      );
      expect(ok, isTrue);
      final code = controller.roomCode!;
      expect(GoalShareCode.isValid(code), isTrue);
      expect(controller.notice, contains(code));
      expect(backend.rooms.containsKey(code), isTrue);

      expect(controller.members, hasLength(1));
      final me = controller.me!;
      expect(me.nickname, '번개러너');
      expect(me.weeklyKm, closeTo(11.5, 1e-9)); // 5.0 + 6.5 (이번 주)
      expect(me.monthlyKm, closeTo(21.5, 1e-9)); // 5 + 6.5 + 10
      expect(me.weeklyRunCount, 2);
      expect(me.monthlyRunCount, 3);
      expect(me.weeklyPercent, closeTo(57.5, 1e-9));
      expect(me.monthlyPercent, closeTo(26.875, 1e-9));
      expect(me.lastRunAt, DateTime(2026, 12, 26, 7, 0));
      expect(me.lastRunKm, closeTo(6.5, 1e-9));
      expect(controller.lastSyncedAt, now);
      expect(controller.friends, isEmpty);
      expect(controller.error, isNull);

      // 프로필이 기기에 저장되어 다시 켜도 같은 방 · 같은 memberId.
      final again = buildController();
      await again.loadLocal();
      expect(again.roomCode, code);
      expect(again.profile!.memberId, controller.profile!.memberId);
    });

    test('방 코드로 참여하면 기존 친구 목록과 내 현황을 함께 보고, 새 러닝은 refresh 로 반영된다', () async {
      backend.seedFriend(
        'RUN-AB12',
        'friend-1',
        nickname: '아침러너',
        weeklyKm: 15,
        weeklyGoalKm: 20,
        monthlyKm: 60,
        monthlyRunCount: 8,
        weeklyRunCount: 3,
        lastRunAt: DateTime(2026, 12, 25, 7, 10),
        lastRunKm: 5.1,
      );
      final controller = buildController();
      await controller.loadLocal();

      final ok = await controller.joinRoom(
        code: 'ab12', // 대소문자 · 접두사 없이도 참여
        nickname: '저녁러너',
        weeklyGoalKm: 10,
        monthlyGoalKm: 40,
      );
      expect(ok, isTrue);
      expect(controller.roomCode, 'RUN-AB12');
      expect(controller.notice, contains('RUN-AB12'));
      expect(controller.members, hasLength(2));
      expect(controller.friends.single.nickname, '아침러너');
      expect(controller.friends.single.weeklyPercent, closeTo(75, 1e-9));
      expect(controller.me!.weeklyPercent, closeTo(115, 1e-9)); // 11.5 / 10
      // 정렬: 주간 달성률 높은 내가 먼저.
      expect(controller.members.first.nickname, '저녁러너');

      // 친구가 응원을 눌러 cheerCount 가 3 이 되었다고 가정.
      await backend.syncMemberStats('RUN-AB12', controller.me!);
      (backend.rooms['RUN-AB12']!['members'] as Map<String, dynamic>)[controller.me!.memberId]!['cheerCount'] = 3;

      // 새 러닝 완주 → refresh 하면 km 는 늘고 응원 수는 유지된다.
      records.add(summaryRecord(id: 'w3', time: DateTime(2026, 12, 26, 12, 0), km: 4.0));
      await controller.refresh();
      expect(controller.me!.weeklyKm, closeTo(15.5, 1e-9));
      expect(controller.me!.weeklyRunCount, 3);
      expect(controller.me!.cheerCount, 3);
      expect(controller.error, isNull);
    });

    test('잘못된 방 코드 · 없는 방이면 오류를 보여 주고 참여하지 않는다', () async {
      final controller = buildController();
      await controller.loadLocal();

      final bad = await controller.joinRoom(
        code: 'no',
        nickname: '러너',
        weeklyGoalKm: 20,
        monthlyGoalKm: 80,
      );
      expect(bad, isFalse);
      expect(controller.hasRoom, isFalse);
      expect(controller.error, contains('RUN-XXXX'));

      final missing = await controller.joinRoom(
        code: 'RUN-ZZZZ',
        nickname: '러너',
        weeklyGoalKm: 20,
        monthlyGoalKm: 80,
      );
      expect(missing, isFalse);
      expect(controller.hasRoom, isFalse);
      expect(controller.error, contains('방을 찾을 수 없어요'));
    });

    test('응원하기는 친구의 cheerCount 만 올리고, 내 자신에게는 보내지 않는다', () async {
      backend.seedFriend('RUN-AB12', 'friend-1', nickname: '아침러너', weeklyKm: 5);
      final controller = buildController();
      await controller.loadLocal();
      await controller.joinRoom(
        code: 'RUN-AB12',
        nickname: '저녁러너',
        weeklyGoalKm: 20,
        monthlyGoalKm: 80,
      );

      await controller.cheerMember('friend-1');
      expect(backend.cheerCalls, 1);
      expect(
        controller.friends.single.cheerCount,
        1,
      );
      expect(controller.notice, contains('아침러너'));
      expect(controller.notice, contains('응원'));

      await controller.cheerMember('friend-1');
      expect(controller.friends.single.cheerCount, 2);

      // 내 memberId 에게는 응원하지 않는다.
      await controller.cheerMember(controller.profile!.memberId);
      expect(backend.cheerCalls, 2);
      expect(controller.me!.cheerCount, 0);
    });

    test('목표를 바꾸면 저장되고 방에 바로 반영된다', () async {
      final controller = buildController();
      await controller.loadLocal();
      await controller.createRoom(nickname: '번개러너', weeklyGoalKm: 20, monthlyGoalKm: 80);
      expect(controller.me!.weeklyPercent, closeTo(57.5, 1e-9));

      await controller.updateGoals(weeklyGoalKm: 40, monthlyGoalKm: 100);
      expect(controller.profile!.weeklyGoalKm, 40);
      expect(controller.profile!.monthlyGoalKm, 100);
      expect(controller.me!.weeklyGoalKm, 40);
      expect(controller.me!.weeklyPercent, closeTo(28.75, 1e-9));
    });

    test('방 나가기: 내 항목이 방에서 지워지고 기기에는 방 코드만 비운다', () async {
      backend.seedFriend('RUN-AB12', 'friend-1', nickname: '아침러너', weeklyKm: 5);
      final controller = buildController();
      await controller.loadLocal();
      await controller.joinRoom(
        code: 'RUN-AB12',
        nickname: '저녁러너',
        weeklyGoalKm: 20,
        monthlyGoalKm: 80,
      );
      final myId = controller.profile!.memberId;

      await controller.leaveRoom();
      expect(controller.hasRoom, isFalse);
      expect(controller.roomCode, isNull);
      expect(controller.members, isEmpty);
      final membersLeft = backend.rooms['RUN-AB12']!['members'] as Map<String, dynamic>;
      expect(membersLeft.containsKey(myId), isFalse);
      expect(membersLeft.containsKey('friend-1'), isTrue); // 친구는 그대로
      // 같은 memberId 는 기기에 남아 있다.
      expect(controller.profile!.memberId, myId);
    });

    test('완주 후 syncAfterRun 은 방에 있을 때만 조용히 동기화한다', () async {
      final controller = buildController();
      await controller.loadLocal();
      expect(await controller.syncAfterRun(), isFalse);

      await controller.createRoom(nickname: '번개러너', weeklyGoalKm: 20, monthlyGoalKm: 80);
      records.add(summaryRecord(id: 'w4', time: DateTime(2026, 12, 26, 14, 0), km: 3.0));
      expect(await controller.syncAfterRun(), isTrue);

      final stored = (backend.rooms[controller.roomCode]!['members'] as Map<String, dynamic>)
          [controller.profile!.memberId] as Map<String, dynamic>;
      expect((stored['weeklyKm'] as num).toDouble(), closeTo(14.5, 1e-9));
      expect(stored['weeklyRunCount'], 3);

      // 서버 오류가 나도 러닝 저장을 막지 않고 false 만 돌려준다.
      backend.failOn = 'sync';
      records.add(summaryRecord(id: 'w5', time: DateTime(2026, 12, 26, 14, 30), km: 1.0));
      expect(await controller.syncAfterRun(), isFalse);
    });

    test('서버 오류는 error 문구로 보여 주고 busy 를 풀어 준다', () async {
      final controller = buildController();
      await controller.loadLocal();
      await controller.createRoom(nickname: '번개러너', weeklyGoalKm: 20, monthlyGoalKm: 80);

      backend.failOn = 'fetchRoom';
      backend.failMessage = '인터넷에 연결되어 있지 않아요. 연결을 확인해 주세요.';
      await controller.refresh();
      expect(controller.error, contains('인터넷에 연결되어 있지 않아요'));
      expect(controller.busy, isFalse);
    });
  });
}
