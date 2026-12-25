import 'package:flutter_test/flutter_test.dart';
import 'package:run3d/models/run_data.dart';
import 'package:run3d/services/activity_stats.dart';

import 'helpers/test_runs.dart';

void main() {
  final r1 = summaryRecord(
    id: 'r1',
    time: DateTime(2026, 12, 8, 5, 33),
    km: 7.42,
    seconds: 2124,
  );
  final r2 = summaryRecord(
    id: 'r2',
    time: DateTime(2026, 12, 20, 9, 0),
    km: 5.11,
    seconds: 1520,
  );
  final r3 = summaryRecord(
    id: 'r3',
    time: DateTime(2026, 12, 23, 18, 0),
    km: 6.0,
    seconds: 1800,
  );
  final r4 = summaryRecord(
    id: 'r4',
    time: DateTime(2026, 11, 30, 7, 0),
    km: 4.0,
    seconds: 1200,
  );
  final r5 = summaryRecord(
    id: 'r5',
    time: DateTime(2025, 12, 31, 7, 0),
    km: 2.0,
    seconds: 600,
  );
  final records = [r1, r2, r3, r4, r5];
  final now = DateTime(2026, 12, 25, 15, 0); // 금요일

  group('활동 기간 집계 (주 · 월 · 년 · 전체)', () {
    test('월: 2026년 12월 총 거리 · 러닝 횟수 · 평균 페이스 · 총 시간 · 일별 막대', () {
      final stats = ActivityStatsCalculator.compute(
        records: records,
        period: ActivityPeriod.month,
        anchor: now,
      );

      expect(ActivityStatsCalculator.periodLabel(ActivityPeriod.month, now),
          '2026년 12월');
      expect(stats.runCount, 3);
      expect(stats.totalDistanceKm, closeTo(18.53, 0.001));
      expect(stats.totalElapsedSeconds, closeTo(5444, 0.001));
      expect(stats.averagePaceSecondsPerKm, closeTo(5444 / 18.53, 0.01));
      expect(RunData.formatPaceQuoted(stats.averagePaceSecondsPerKm), "4'54\"");
      expect(stats.averageDistancePerRunKm, closeTo(18.53 / 3, 0.001));
      expect(stats.records.map((r) => r.id).toList(), ['r3', 'r2', 'r1']);

      // 12월은 31일 막대.
      expect(stats.buckets.length, 31);
      expect(stats.buckets[0].label, '1');
      expect(stats.buckets[7].distanceKm, closeTo(7.42, 0.001)); // 12/8
      expect(stats.buckets[19].distanceKm, closeTo(5.11, 0.001)); // 12/20
      expect(stats.buckets[22].distanceKm, closeTo(6.0, 0.001)); // 12/23
      expect(stats.buckets[0].distanceKm, 0);
      expect(stats.buckets.fold<double>(0, (s, b) => s + b.distanceKm),
          closeTo(18.53, 0.001));
    });

    test('주: 월요일~일요일 범위이고 요일별 7개 막대', () {
      final stats = ActivityStatsCalculator.compute(
        records: records,
        period: ActivityPeriod.week,
        anchor: now,
      );

      expect(ActivityStatsCalculator.periodLabel(ActivityPeriod.week, now),
          '2026년 12월 21일 – 27일');
      expect(stats.runCount, 1);
      expect(stats.totalDistanceKm, closeTo(6.0, 0.001));
      expect(stats.buckets.length, 7);
      expect(stats.buckets.map((b) => b.label).toList(),
          ['월', '화', '수', '목', '금', '토', '일']);
      expect(stats.buckets[2].distanceKm, closeTo(6.0, 0.001)); // 수요일 12/23
      expect(stats.buckets[0].distanceKm, 0);
      expect(RunData.formatDurationClock(stats.totalElapsedSeconds), '30:00');
    });

    test('주 경계: 이전 주 일요일 기록은 이번 주에 들어가지 않는다', () {
      final prevWeek = ActivityStatsCalculator.compute(
        records: records,
        period: ActivityPeriod.week,
        anchor: DateTime(2026, 12, 20, 12, 0), // 일요일
      );
      expect(ActivityStatsCalculator.periodLabel(
              ActivityPeriod.week, DateTime(2026, 12, 20)),
          '2026년 12월 14일 – 20일');
      expect(prevWeek.totalDistanceKm, closeTo(5.11, 0.001)); // r2
      expect(prevWeek.buckets[6].distanceKm, closeTo(5.11, 0.001));

      // 월요일 00:00 · 일요일 23:59 은 포함, 다음 월요일 00:00 은 제외.
      final monday = summaryRecord(
          id: 'mon', time: DateTime(2026, 12, 21, 0, 0), km: 1);
      final sunday = summaryRecord(
          id: 'sun', time: DateTime(2026, 12, 27, 23, 59), km: 1);
      final nextMon = summaryRecord(
          id: 'next', time: DateTime(2026, 12, 28, 0, 0), km: 1);
      final stats = ActivityStatsCalculator.compute(
        records: [monday, sunday, nextMon],
        period: ActivityPeriod.week,
        anchor: now,
      );
      expect(stats.runCount, 2);
      expect(stats.totalDistanceKm, closeTo(2.0, 0.001));
    });

    test('년: 2026년 12개월 막대에 11월 기록도 포함된다', () {
      final stats = ActivityStatsCalculator.compute(
        records: records,
        period: ActivityPeriod.year,
        anchor: now,
      );

      expect(ActivityStatsCalculator.periodLabel(ActivityPeriod.year, now),
          '2026년');
      expect(stats.runCount, 4);
      expect(stats.totalDistanceKm, closeTo(22.53, 0.001));
      expect(stats.buckets.length, 12);
      expect(stats.buckets[10].label, '11월');
      expect(stats.buckets[10].distanceKm, closeTo(4.0, 0.001));
      expect(stats.buckets[11].label, '12월');
      expect(stats.buckets[11].distanceKm, closeTo(18.53, 0.001));
      expect(stats.totalElapsedSeconds, closeTo(6644, 0.001));
      expect(RunData.formatDurationClock(stats.totalElapsedSeconds), '1:50:44');
    });

    test('전체: 가장 오래된 기록부터 월별 막대 (2년 넘으면 연별)', () {
      final stats = ActivityStatsCalculator.compute(
        records: records,
        period: ActivityPeriod.all,
        anchor: now,
      );

      expect(ActivityStatsCalculator.periodLabel(ActivityPeriod.all, now),
          '전체 기간');
      expect(stats.runCount, 5);
      expect(stats.totalDistanceKm, closeTo(24.53, 0.001));
      expect(stats.buckets.length, 13); // 2025-12 ~ 2026-12
      expect(stats.buckets.first.label, '25.12');
      expect(stats.buckets.first.distanceKm, closeTo(2.0, 0.001));
      expect(stats.buckets.last.label, '26.12');
      expect(stats.buckets.last.distanceKm, closeTo(18.53, 0.001));

      // 25개월 이상이면 연별 막대로 바뀐다.
      final old = summaryRecord(
        id: 'old',
        time: DateTime(2024, 1, 10, 7, 0),
        km: 4.0,
        seconds: 1200,
      );
      final yearly = ActivityStatsCalculator.compute(
        records: [...records, old],
        period: ActivityPeriod.all,
        anchor: now,
      );
      expect(yearly.buckets.map((b) => b.label).toList(),
          ['2024년', '2025년', '2026년']);
      expect(yearly.buckets.last.distanceKm, closeTo(22.53, 0.001));
    });

    test('기록이 없으면 0 거리 · 0회 · 빈 기록 목록', () {
      final stats = ActivityStatsCalculator.compute(
        records: const [],
        period: ActivityPeriod.month,
        anchor: now,
      );
      expect(stats.runCount, 0);
      expect(stats.totalDistanceKm, 0);
      expect(stats.averagePaceSecondsPerKm, isNull);
      expect(stats.averageDistancePerRunKm, isNull);
      expect(stats.records, isEmpty);
      expect(stats.buckets.length, 31);
      expect(stats.buckets.every((b) => b.distanceKm == 0), isTrue);
    });
  });
}
