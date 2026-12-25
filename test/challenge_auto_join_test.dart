import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:run3d/services/challenge_repository.dart';
import 'package:run3d/services/challenge_service.dart';

import 'helpers/test_runs.dart';

void main() {
  final now = DateTime(2026, 12, 25, 15, 0); // 금요일

  group('미참여 챌린지 자동 참여 + 스탬프 지급 (v1.7.0)', () {
    late Directory tempDir;
    late ChallengeRepository repo;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('run3d_auto_join_');
      repo = ChallengeRepository(
        directoryProvider: () async => tempDir,
        writer: (file, content) async => file.writeAsString(content),
      );
      await repo.load();
    });

    tearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    test('완료된 챌린지 uniqueId 를 모두 돌려준다 (참여 여부와 무관)', () {
      final records = [
        summaryRecord(
          id: 'a',
          time: DateTime(2026, 12, 23, 18, 0),
          km: 6.0,
          seconds: 1800,
        ),
      ];
      final ids = ChallengeService.completedUniqueIds(
        records: records,
        stamps: const [],
        now: now,
      );
      expect(ids, containsAll(['weekly_5k@W20261221', 'first_run@Q']));
      expect(ids, isNot(contains('weekly_10k@W20261221')));
    });

    test('참여하기를 누르지 않았어도 5km · 10km 달성 시 자동 참여 + 스탬프 즉시 지급', () async {
      expect(repo.isJoined('weekly_5k@W20261221'), isFalse);

      // 1차: 6km 완주 → 주간 5K · 첫 러닝 자동 참여 + 스탬프.
      final firstFresh = await ChallengeService.awardForRecords(
        records: [
          summaryRecord(
            id: 'a',
            time: DateTime(2026, 12, 23, 18, 0),
            km: 6.0,
            seconds: 1800,
          ),
        ],
        stamps: repo.stamps,
        now: now,
        joinCompleted: repo.joinAll,
        addStamps: repo.addStamps,
      );
      expect(firstFresh.map((s) => s.id).toList(),
          containsAll(['weekly_5k@W20261221', 'first_run@Q']));
      expect(repo.isJoined('weekly_5k@W20261221'), isTrue);
      expect(repo.isJoined('first_run@Q'), isTrue);
      expect(repo.isJoined('weekly_10k@W20261221'), isFalse);
      expect(repo.stamps.length, 2);

      // 2차: 4km 더 달려 주간 10km 도달 → 주간 10K 자동 참여 + 스탬프.
      final secondFresh = await ChallengeService.awardForRecords(
        records: [
          summaryRecord(
            id: 'a',
            time: DateTime(2026, 12, 23, 18, 0),
            km: 6.0,
            seconds: 1800,
          ),
          summaryRecord(
            id: 'b',
            time: DateTime(2026, 12, 25, 7, 0),
            km: 4.0,
            seconds: 1200,
          ),
        ],
        stamps: repo.stamps,
        now: now,
        joinCompleted: repo.joinAll,
        addStamps: repo.addStamps,
      );
      expect(secondFresh.map((s) => s.id).toList(), ['weekly_10k@W20261221']);
      expect(repo.isJoined('weekly_10k@W20261221'), isTrue);
      expect(repo.stamps.length, 3);

      // 같은 기록으로 다시 계산해도 중복 지급하지 않는다.
      final again = await ChallengeService.awardForRecords(
        records: [
          summaryRecord(
            id: 'a',
            time: DateTime(2026, 12, 23, 18, 0),
            km: 6.0,
            seconds: 1800,
          ),
          summaryRecord(
            id: 'b',
            time: DateTime(2026, 12, 25, 7, 0),
            km: 4.0,
            seconds: 1200,
          ),
        ],
        stamps: repo.stamps,
        now: now,
        joinCompleted: repo.joinAll,
        addStamps: repo.addStamps,
      );
      expect(again, isEmpty);
      expect(repo.stamps.length, 3);
    });

    test('joinAll 은 참여 상태를 영구 저장하고 새로 추가된 개수를 돌려준다', () async {
      final added = await repo.joinAll(['weekly_5k@W20261221', 'first_run@Q']);
      expect(added, 2);
      expect(await repo.joinAll(['weekly_5k@W20261221']), 0);

      final reloaded = ChallengeRepository(
        directoryProvider: () async => tempDir,
        writer: (file, content) async => file.writeAsString(content),
      );
      await reloaded.load();
      expect(reloaded.isJoined('weekly_5k@W20261221'), isTrue);
      expect(reloaded.isJoined('first_run@Q'), isTrue);
      expect(reloaded.stamps, isEmpty);

      // 기존 toggleJoin 해제는 그대로 동작한다.
      expect(await reloaded.toggleJoin('weekly_5k@W20261221'), isFalse);
      expect(reloaded.isJoined('weekly_5k@W20261221'), isFalse);
      expect(reloaded.stamps, isEmpty);
    });
  });
}
