import 'package:flutter_test/flutter_test.dart';
import 'package:run3d/models/run_challenge.dart';
import 'package:run3d/services/challenge_service.dart';

import 'helpers/test_runs.dart';

void main() {
  final now = DateTime(2026, 12, 25, 15, 0); // 금요일

  group('챌린지 목록 · 기간 계산 (v1.6.0)', () {
    test('주간 5/10/15K · 월간 25/30/100K · 첫 러닝/연속 러닝 퀘스트가 있다', () {
      final catalog = ChallengeService.catalog(now);
      final ids = catalog.map((c) => c.id).toList();
      expect(
        ids,
        containsAll([
          'weekly_5k',
          'weekly_10k',
          'weekly_15k',
          'monthly_25k',
          'monthly_30k',
          'monthly_100k',
          'first_run',
          'streak_3',
          'streak_7',
        ]),
      );
      final w5 = catalog.firstWhere((c) => c.id == 'weekly_5k');
      expect(w5.title, '12월 주간 챌린지');
      expect(w5.description, '이번 주 5km를 달려보세요.');
      expect(w5.badge, '5K');
      expect(w5.targetKm, 5);
      expect(w5.period, ChallengePeriod.weekly);

      final m100 = catalog.firstWhere((c) => c.id == 'monthly_100k');
      expect(m100.title, '12월 100K 챌린지');
      expect(m100.description, '이번 달에 100km를 달려보세요.');
      expect(m100.badge, '100K');
      expect(m100.targetKm, 100);
      expect(m100.period, ChallengePeriod.monthly);
    });

    test('남은 일수: 금요일 기준 주간 2일 · 월간 6일, 마지막 날은 0일', () {
      expect(ChallengeService.remainingDays(ChallengePeriod.weekly, now), 2);
      expect(ChallengeService.remainingDays(ChallengePeriod.monthly, now), 6);
      expect(
        ChallengeService.remainingDays(
            ChallengePeriod.weekly, DateTime(2026, 12, 27, 9, 0)),
        0,
      );
      expect(
        ChallengeService.remainingDays(
            ChallengePeriod.monthly, DateTime(2026, 12, 31, 23, 0)),
        0,
      );
      expect(
        ChallengeService.remainingDays(
            ChallengePeriod.weekly, DateTime(2026, 12, 21, 0, 0)),
        6,
      );
      expect(ChallengeService.remainingDays(ChallengePeriod.quest, now), -1);
    });

    test('기간 키: 주간은 월요일 날짜, 월간은 연·월, 퀘스트는 Q', () {
      expect(ChallengeService.periodKeyFor(ChallengePeriod.weekly, now),
          'W20261221');
      expect(ChallengeService.periodKeyFor(ChallengePeriod.monthly, now),
          'M202612');
      expect(ChallengeService.periodKeyFor(ChallengePeriod.quest, now), 'Q');
      expect(
        ChallengeService.periodKeyFor(
            ChallengePeriod.monthly, DateTime(2027, 1, 1)),
        'M202701',
      );
    });
  });

  group('챌린지 진행률 · 스탬프 지급', () {
    final rA = summaryRecord(
      id: 'a',
      time: DateTime(2026, 12, 23, 18, 0),
      km: 6.0,
      seconds: 1800,
    );

    test('이번 주 6km 기록으로 주간 5K 달성 · 주간 10K 진행률 60% · 월간 25K 24%', () {
      final progress = ChallengeService.evaluate(
        records: [rA],
        stamps: const [],
        now: now,
      );
      ChallengeProgress byId(String id) =>
          progress.firstWhere((p) => p.challenge.id == id);

      final w5 = byId('weekly_5k');
      expect(w5.progressKm, closeTo(6.0, 0.001));
      expect(w5.fraction, 1.0);
      expect(w5.completed, isTrue);
      expect(w5.stampEarned, isFalse);
      expect(w5.remainingDays, 2);
      expect(w5.statusText, '목표 달성!');

      final w10 = byId('weekly_10k');
      expect(w10.completed, isFalse);
      expect(w10.fraction, closeTo(0.6, 0.001));
      expect(w10.percentText, '60%');
      expect(w10.remainingKm, closeTo(4.0, 0.001));
      expect(w10.statusText, '4.0km 남음 · 2일 남음');

      final m25 = byId('monthly_25k');
      expect(m25.fraction, closeTo(0.24, 0.001));
      expect(m25.percentText, '24%');
      expect(m25.remainingKm, closeTo(19.0, 0.001));
      expect(m25.remainingDays, 6);
      expect(m25.statusText, '19km 남음 · 6일 남음');

      final m100 = byId('monthly_100k');
      expect(m100.remainingKm, closeTo(94.0, 0.001));
      expect(m100.statusText, '94km 남음 · 6일 남음');

      final first = byId('first_run');
      expect(first.completed, isTrue);
      expect(first.fraction, 1.0);

      final streak3 = byId('streak_3');
      expect(streak3.completed, isFalse);
      expect(streak3.streakDays, 1);
      expect(streak3.fraction, closeTo(1 / 3, 0.001));
      expect(streak3.statusText, '2일 더 이어가면 획득');
    });

    test('달성한 챌린지는 스탬프를 한 번만 지급한다', () {
      final fresh = ChallengeService.collectNewStamps(
        records: [rA],
        stamps: const [],
        now: now,
      );
      expect(fresh.map((s) => s.id).toList(), [
        'weekly_5k@W20261221',
        'first_run@Q',
      ]);
      expect(fresh.first.badge, '5K');
      expect(fresh.first.title, '12월 주간 챌린지');
      expect(fresh.first.earnedAt, now);

      final again = ChallengeService.collectNewStamps(
        records: [rA],
        stamps: fresh,
        now: now,
      );
      expect(again, isEmpty);

      final progress = ChallengeService.evaluate(
        records: [rA],
        stamps: fresh,
        now: now,
      );
      final w5 = progress.firstWhere((p) => p.challenge.id == 'weekly_5k');
      expect(w5.stampEarned, isTrue);
      expect(w5.statusText, '목표 달성 · 스탬프 획득');
    });

    test('지난 기간 기록은 이번 주/이번 달 챌린지에 들어가지 않는다', () {
      final prevWeek = summaryRecord(
        id: 'prev',
        time: DateTime(2026, 12, 20, 9, 0), // 일요일 (지난 주)
        km: 30.0,
        seconds: 9000,
      );
      final progress = ChallengeService.evaluate(
        records: [prevWeek],
        stamps: const [],
        now: now,
      );
      final w5 = progress.firstWhere((p) => p.challenge.id == 'weekly_5k');
      expect(w5.progressKm, 0);
      expect(w5.completed, isFalse);
      final m25 = progress.firstWhere((p) => p.challenge.id == 'monthly_25k');
      expect(m25.progressKm, closeTo(30.0, 0.001));
      expect(m25.completed, isTrue);

      // 다음 달이 되면 월간 챌린지는 새 기간(0km)으로 리셋된다.
      final nextMonth = DateTime(2027, 1, 2, 9, 0);
      final nextProgress = ChallengeService.evaluate(
        records: [prevWeek],
        stamps: const [],
        now: nextMonth,
      );
      final m25next =
          nextProgress.firstWhere((p) => p.challenge.id == 'monthly_25k');
      expect(m25next.periodKey, 'M202701');
      expect(m25next.progressKm, 0);
      expect(m25next.completed, isFalse);
    });

    test('연속 러닝: 3일 연속이면 3일 스탬프, 하루 빠지면 최장 연속만 센다', () {
      final records = [
        summaryRecord(
            id: 'd1', time: DateTime(2026, 12, 22, 7, 0), km: 3, seconds: 1000),
        summaryRecord(
            id: 'd2', time: DateTime(2026, 12, 23, 7, 0), km: 3, seconds: 1000),
        summaryRecord(
            id: 'd3', time: DateTime(2026, 12, 24, 7, 0), km: 3, seconds: 1000),
      ];
      expect(ChallengeService.bestStreakDays(records), 3);
      final progress = ChallengeService.evaluate(
        records: records,
        stamps: const [],
        now: now,
      );
      final streak3 = progress.firstWhere((p) => p.challenge.id == 'streak_3');
      expect(streak3.completed, isTrue);
      expect(streak3.fraction, 1.0);
      expect(
        ChallengeService.collectNewStamps(
          records: records,
          stamps: const [],
          now: now,
        ).map((s) => s.id),
        contains('streak_3@Q'),
      );

      final gapped = [records[0], records[2]]; // 22일, 24일 (하루 빠짐)
      expect(ChallengeService.bestStreakDays(gapped), 1);
      final gapProgress = ChallengeService.evaluate(
        records: gapped,
        stamps: const [],
        now: now,
      );
      expect(
        gapProgress.firstWhere((p) => p.challenge.id == 'streak_3').completed,
        isFalse,
      );
    });

    test('거리 달성 인정 오차 10m 와 4.995km 경계', () {
      final justDone = summaryRecord(
          id: 'j', time: DateTime(2026, 12, 23, 7, 0), km: 4.995, seconds: 1500);
      final short = summaryRecord(
          id: 's', time: DateTime(2026, 12, 23, 7, 0), km: 4.98, seconds: 1500);
      final done = ChallengeService.evaluate(
        records: [justDone],
        stamps: const [],
        now: now,
      ).firstWhere((p) => p.challenge.id == 'weekly_5k');
      expect(done.completed, isTrue);
      final notDone = ChallengeService.evaluate(
        records: [short],
        stamps: const [],
        now: now,
      ).firstWhere((p) => p.challenge.id == 'weekly_5k');
      expect(notDone.completed, isFalse);
    });
  });
}
