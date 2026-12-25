import 'dart:math' as math;

import '../models/run_challenge.dart';
import '../models/run_record.dart';

/// 챌린지 하나의 진행 상황.
class ChallengeProgress {
  final Challenge challenge;

  /// 기간별 챌린지 인스턴스 키. 예: `W20261221`, `M202612`, `Q`
  final String periodKey;

  /// 챌린지 인스턴스 고유 id. 예: `weekly_5k@W20261221`
  final String uniqueId;

  final double progressKm;
  final double targetKm;
  final int progressRuns;
  final int targetRuns;
  final int streakDays;
  final int targetStreakDays;

  /// 0~1 진행률.
  final double fraction;

  final bool completed;
  final bool stampEarned;

  /// 남은 일수 (주간 · 월간). 퀘스트는 -1.
  final int remainingDays;

  const ChallengeProgress({
    required this.challenge,
    required this.periodKey,
    required this.uniqueId,
    required this.progressKm,
    required this.targetKm,
    required this.progressRuns,
    required this.targetRuns,
    required this.streakDays,
    required this.targetStreakDays,
    required this.fraction,
    required this.completed,
    required this.stampEarned,
    required this.remainingDays,
  });

  bool get isDistanceChallenge => challenge.period != ChallengePeriod.quest;

  /// 남은 거리(km).
  double get remainingKm {
    if (!isDistanceChallenge) return 0;
    final left = targetKm - progressKm;
    return left > 0 ? left : 0;
  }

  /// 진행률 표기. 예: `43%`
  String get percentText => '${(fraction * 100).round()}%';

  /// 카드에 표시할 상태 문구.
  String get statusText {
    if (completed) {
      return stampEarned ? '목표 달성 · 스탬프 획득' : '목표 달성!';
    }
    switch (challenge.period) {
      case ChallengePeriod.weekly:
      case ChallengePeriod.monthly:
        final remain = remainingKm;
        final kmText =
            remain >= 10 ? remain.toStringAsFixed(0) : remain.toStringAsFixed(1);
        final dayText = remainingDays <= 0 ? '오늘 마감' : '$remainingDays일 남음';
        return '${kmText}km 남음 · $dayText';
      case ChallengePeriod.quest:
        if (challenge.targetRuns != null) {
          final left = (targetRuns - progressRuns).clamp(0, targetRuns);
          return '러닝 $left회 남음';
        }
        final left = (targetStreakDays - streakDays).clamp(0, targetStreakDays);
        return '$left일 더 이어가면 획득';
    }
  }
}

/// 챌린지 정의 · 진행률 계산 · 스탬프 지급 로직 (v1.6.0).
class ChallengeService {
  ChallengeService._();

  /// 주간 5/10/15K · 월간 25/30/100K · 첫 러닝 · 연속 러닝 퀘스트 목록.
  static List<Challenge> catalog(DateTime now) {
    final m = now.month;
    return [
      Challenge(
        id: 'weekly_5k',
        badge: '5K',
        title: '$m월 주간 챌린지',
        description: '이번 주 5km를 달려보세요.',
        period: ChallengePeriod.weekly,
        targetKm: 5,
      ),
      Challenge(
        id: 'weekly_10k',
        badge: '10K',
        title: '$m월 주간 챌린지',
        description: '이번 주 10km를 달려보세요.',
        period: ChallengePeriod.weekly,
        targetKm: 10,
      ),
      Challenge(
        id: 'weekly_15k',
        badge: '15K',
        title: '$m월 주간 챌린지',
        description: '이번 주 15km를 달려보세요.',
        period: ChallengePeriod.weekly,
        targetKm: 15,
      ),
      Challenge(
        id: 'monthly_25k',
        badge: '25K',
        title: '$m월 25K 챌린지',
        description: '이번 달에 25km를 달려보세요.',
        period: ChallengePeriod.monthly,
        targetKm: 25,
      ),
      Challenge(
        id: 'monthly_30k',
        badge: '30K',
        title: '$m월 30K 챌린지',
        description: '이번 달에 30km를 달려보세요.',
        period: ChallengePeriod.monthly,
        targetKm: 30,
      ),
      Challenge(
        id: 'monthly_100k',
        badge: '100K',
        title: '$m월 100K 챌린지',
        description: '이번 달에 100km를 달려보세요.',
        period: ChallengePeriod.monthly,
        targetKm: 100,
      ),
      const Challenge(
        id: 'first_run',
        badge: '첫발',
        title: '첫 러닝',
        description: '첫 러닝을 완료하고 첫 스탬프를 받아보세요.',
        period: ChallengePeriod.quest,
        targetRuns: 1,
      ),
      const Challenge(
        id: 'streak_3',
        badge: '3일',
        title: '3일 연속 러닝',
        description: '3일 연속으로 달려보세요.',
        period: ChallengePeriod.quest,
        targetStreakDays: 3,
      ),
      const Challenge(
        id: 'streak_7',
        badge: '7일',
        title: '7일 연속 러닝',
        description: '7일 연속으로 달려보세요.',
        period: ChallengePeriod.quest,
        targetStreakDays: 7,
      ),
    ];
  }

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static DateTime periodStart(ChallengePeriod period, DateTime now) {
    switch (period) {
      case ChallengePeriod.weekly:
        final day = _dateOnly(now);
        return day.subtract(Duration(days: day.weekday - DateTime.monday));
      case ChallengePeriod.monthly:
        return DateTime(now.year, now.month, 1);
      case ChallengePeriod.quest:
        return DateTime(2000, 1, 1);
    }
  }

  static DateTime periodEndExclusive(ChallengePeriod period, DateTime now) {
    switch (period) {
      case ChallengePeriod.weekly:
        return periodStart(ChallengePeriod.weekly, now)
            .add(const Duration(days: 7));
      case ChallengePeriod.monthly:
        return DateTime(now.year, now.month + 1, 1);
      case ChallengePeriod.quest:
        return DateTime(9999, 1, 1);
    }
  }

  /// 남은 일수. 기간 마지막 날까지 며칠 남았는지 (오늘 제외).
  static int remainingDays(ChallengePeriod period, DateTime now) {
    if (period == ChallengePeriod.quest) return -1;
    final today = _dateOnly(now);
    final end = periodEndExclusive(period, now);
    final lastDay = end.subtract(const Duration(days: 1));
    final diff = lastDay.difference(today).inDays;
    return diff < 0 ? 0 : diff;
  }

  /// 기간 키. 주간 `W20261221` · 월간 `M202612` · 퀘스트 `Q`
  static String periodKeyFor(ChallengePeriod period, DateTime now) {
    String two(int v) => v.toString().padLeft(2, '0');
    switch (period) {
      case ChallengePeriod.weekly:
        final start = periodStart(ChallengePeriod.weekly, now);
        return 'W${start.year}${two(start.month)}${two(start.day)}';
      case ChallengePeriod.monthly:
        return 'M${now.year}${two(now.month)}';
      case ChallengePeriod.quest:
        return 'Q';
    }
  }

  static String uniqueIdFor(Challenge challenge, DateTime now) {
    return '${challenge.id}@${periodKeyFor(challenge.period, now)}';
  }

  /// 기록 날짜 기준 가장 긴 연속 러닝 일수.
  static int bestStreakDays(List<RunRecord> records) {
    if (records.isEmpty) return 0;
    final days = <DateTime>{};
    for (final r in records) {
      final t = r.activityTime;
      days.add(DateTime(t.year, t.month, t.day));
    }
    final sorted = days.toList()..sort();
    var best = 1;
    var current = 1;
    for (var i = 1; i < sorted.length; i++) {
      final diff = sorted[i].difference(sorted[i - 1]).inDays;
      if (diff == 1) {
        current++;
        if (current > best) best = current;
      } else if (diff > 1) {
        current = 1;
      }
    }
    return best;
  }

  static const double _distanceToleranceKm = 0.01; // 10m

  /// 현재 기간 기준으로 모든 챌린지의 진행률을 계산한다.
  static List<ChallengeProgress> evaluate({
    required List<RunRecord> records,
    required List<RunStamp> stamps,
    required DateTime now,
  }) {
    final weekStart = periodStart(ChallengePeriod.weekly, now);
    final weekEnd = periodEndExclusive(ChallengePeriod.weekly, now);
    final monthStart = periodStart(ChallengePeriod.monthly, now);
    final monthEnd = periodEndExclusive(ChallengePeriod.monthly, now);

    var weekKm = 0.0;
    var monthKm = 0.0;
    for (final r in records) {
      final t = r.activityTime;
      final km = r.distanceMeters / 1000.0;
      if (!t.isBefore(weekStart) && t.isBefore(weekEnd)) weekKm += km;
      if (!t.isBefore(monthStart) && t.isBefore(monthEnd)) monthKm += km;
    }
    final runCount = records.length;
    final streak = bestStreakDays(records);
    final remainingWeek = remainingDays(ChallengePeriod.weekly, now);
    final remainingMonth = remainingDays(ChallengePeriod.monthly, now);
    final earnedIds = stamps.map((s) => s.id).toSet();

    final result = <ChallengeProgress>[];
    for (final c in catalog(now)) {
      final periodKey = periodKeyFor(c.period, now);
      final uniqueId = '${c.id}@$periodKey';
      double progressKm = 0;
      double targetKm = 0;
      int progressRuns = 0;
      int targetRuns = 0;
      int streakDays = 0;
      int targetStreakDays = 0;
      var fraction = 0.0;
      var completed = false;
      var remaining = -1;

      switch (c.period) {
        case ChallengePeriod.weekly:
        case ChallengePeriod.monthly:
          targetKm = c.targetKm ?? 0;
          progressKm = c.period == ChallengePeriod.weekly ? weekKm : monthKm;
          completed = targetKm > 0 && progressKm >= targetKm - _distanceToleranceKm;
          fraction = targetKm > 0
              ? (progressKm / targetKm).clamp(0.0, 1.0).toDouble()
              : 0;
          if (completed) fraction = 1;
          remaining = c.period == ChallengePeriod.weekly
              ? remainingWeek
              : remainingMonth;
          break;
        case ChallengePeriod.quest:
          if (c.targetRuns != null) {
            targetRuns = c.targetRuns!;
            progressRuns = runCount;
            completed = progressRuns >= targetRuns;
            fraction = targetRuns > 0
                ? (progressRuns / targetRuns).clamp(0.0, 1.0).toDouble()
                : 0;
          } else if (c.targetStreakDays != null) {
            targetStreakDays = c.targetStreakDays!;
            streakDays = streak;
            completed = streakDays >= targetStreakDays;
            fraction = targetStreakDays > 0
                ? (streakDays / targetStreakDays).clamp(0.0, 1.0).toDouble()
                : 0;
          }
          break;
      }

      result.add(
        ChallengeProgress(
          challenge: c,
          periodKey: periodKey,
          uniqueId: uniqueId,
          progressKm: progressKm,
          targetKm: targetKm,
          progressRuns: progressRuns,
          targetRuns: targetRuns,
          streakDays: streakDays,
          targetStreakDays: targetStreakDays,
          fraction: fraction,
          completed: completed,
          stampEarned: earnedIds.contains(uniqueId),
          remainingDays: remaining,
        ),
      );
    }
    return result;
  }

  /// 목표를 달성한 챌린지의 uniqueId 목록 (참여 여부와 상관없이, v1.7.0).
  ///
  /// 사용자가 `참여하기`를 누르지 않은 챌린지라도 기록이 목표 조건을 달성하면
  /// 자동으로 참여 처리하기 위해 쓴다.
  static List<String> completedUniqueIds({
    required List<RunRecord> records,
    required List<RunStamp> stamps,
    required DateTime now,
  }) {
    return evaluate(records: records, stamps: stamps, now: now)
        .where((p) => p.completed)
        .map((p) => p.uniqueId)
        .toList();
  }

  /// 방금 달성했지만 아직 스탬프함에 없는 스탬프를 만들어 돌려준다.
  static List<RunStamp> collectNewStamps({
    required List<RunRecord> records,
    required List<RunStamp> stamps,
    required DateTime now,
  }) {
    final progress = evaluate(records: records, stamps: stamps, now: now);
    final out = <RunStamp>[];
    for (final p in progress) {
      if (!p.completed || p.stampEarned) continue;
      out.add(
        RunStamp(
          id: p.uniqueId,
          challengeId: p.challenge.id,
          badge: p.challenge.badge,
          title: p.challenge.title,
          periodKey: p.periodKey,
          earnedAt: now,
        ),
      );
    }
    return out;
  }

  /// [records] 로 방금 달성한 챌린지를 자동 참여 처리하고 스탬프를 지급한다.
  ///
  /// v1.7.0: `참여하기`를 누르지 않은 챌린지라도 목표를 달성하면 참여 상태로 바꾸고
  /// 스탬프를 즉시 지급한다. 실제로 새로 지급된 스탬프를 돌려준다.
  /// [joinCompleted], [addStamps] 는 저장소 콜백이다.
  static Future<List<RunStamp>> awardForRecords({
    required List<RunRecord> records,
    required List<RunStamp> stamps,
    required DateTime now,
    required Future<int> Function(Iterable<String> uniqueIds) joinCompleted,
    required Future<List<RunStamp>> Function(Iterable<RunStamp> stamps) addStamps,
  }) async {
    final fresh = collectNewStamps(records: records, stamps: stamps, now: now);
    final completed = completedUniqueIds(
      records: records,
      stamps: stamps,
      now: now,
    );
    if (completed.isNotEmpty) await joinCompleted(completed);
    if (fresh.isNotEmpty) return addStamps(fresh);
    return const <RunStamp>[];
  }

  /// [targetKm] 대비 [records] 거리(km)의 진행 비율 (테스트·표시용).
  static double fractionOf(double progressKm, double targetKm) {
    if (targetKm <= 0) return 0;
    return math.min(1.0, math.max(0.0, progressKm / targetKm));
  }
}
