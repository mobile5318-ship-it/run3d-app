import '../models/run_record.dart';

/// 활동 화면의 기간 전환 탭 (나이키 런 클럽 스타일).
enum ActivityPeriod { week, month, year, all }

extension ActivityPeriodLabel on ActivityPeriod {
  String get label => switch (this) {
        ActivityPeriod.week => '주',
        ActivityPeriod.month => '월',
        ActivityPeriod.year => '년',
        ActivityPeriod.all => '전체',
      };
}

/// 막대 그래프의 막대 하나.
class ActivityBucket {
  final String label;
  final DateTime start;

  /// 이 구간의 누적 거리(km).
  final double distanceKm;

  const ActivityBucket({
    required this.label,
    required this.start,
    required this.distanceKm,
  });
}

/// 선택한 기간의 누적 활동 통계.
class ActivityStats {
  final ActivityPeriod period;
  final DateTime anchor;

  /// 기간 시작(포함).
  final DateTime start;

  /// 기간 끝(제외).
  final DateTime end;

  final double totalDistanceKm;
  final int runCount;
  final double totalElapsedSeconds;

  /// 총 시간 / 총 거리 로 계산한 평균 페이스(초/km).
  final double? averagePaceSecondsPerKm;

  /// 러닝 1회당 평균 거리(km). 차트의 점선(평균)에 쓴다.
  final double? averageDistancePerRunKm;

  final List<ActivityBucket> buckets;

  /// 기간 안의 기록 (최신순).
  final List<RunRecord> records;

  const ActivityStats({
    required this.period,
    required this.anchor,
    required this.start,
    required this.end,
    required this.totalDistanceKm,
    required this.runCount,
    required this.totalElapsedSeconds,
    required this.averagePaceSecondsPerKm,
    required this.averageDistancePerRunKm,
    required this.buckets,
    required this.records,
  });

  bool get isEmpty => runCount == 0;
}

/// 활동 통계 계산 (주 · 월 · 년 · 전체).
class ActivityStatsCalculator {
  ActivityStatsCalculator._();

  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  /// 월요일 시작 주.
  static DateTime startOfWeek(DateTime d) {
    final day = dateOnly(d);
    return day.subtract(Duration(days: day.weekday - DateTime.monday));
  }

  static DateTime startOfMonth(DateTime d) => DateTime(d.year, d.month, 1);

  static DateTime startOfYear(DateTime d) => DateTime(d.year, 1, 1);

  static DateTime periodStart(
    ActivityPeriod period,
    DateTime anchor, {
    List<RunRecord> records = const [],
  }) {
    switch (period) {
      case ActivityPeriod.week:
        return startOfWeek(anchor);
      case ActivityPeriod.month:
        return startOfMonth(anchor);
      case ActivityPeriod.year:
        return startOfYear(anchor);
      case ActivityPeriod.all:
        if (records.isEmpty) return startOfYear(anchor);
        var earliest = dateOnly(records.first.activityTime);
        for (final r in records) {
          final d = dateOnly(r.activityTime);
          if (d.isBefore(earliest)) earliest = d;
        }
        return earliest;
    }
  }

  static DateTime periodEndExclusive(
    ActivityPeriod period,
    DateTime anchor, {
    List<RunRecord> records = const [],
  }) {
    switch (period) {
      case ActivityPeriod.week:
        return startOfWeek(anchor).add(const Duration(days: 7));
      case ActivityPeriod.month:
        return DateTime(anchor.year, anchor.month + 1, 1);
      case ActivityPeriod.year:
        return DateTime(anchor.year + 1, 1, 1);
      case ActivityPeriod.all:
        return DateTime(anchor.year, anchor.month, anchor.day + 1);
    }
  }

  /// 기간 선택에 표시할 문구. 예: `2026년 12월`, `2026년 12월 21일 – 27일`, `전체 기간`.
  static String periodLabel(ActivityPeriod period, DateTime anchor) {
    switch (period) {
      case ActivityPeriod.week:
        final start = startOfWeek(anchor);
        final last = start.add(const Duration(days: 6));
        if (start.year != last.year) {
          return '${start.year}년 ${start.month}월 ${start.day}일 – '
              '${last.year}년 ${last.month}월 ${last.day}일';
        }
        if (start.month != last.month) {
          return '${start.year}년 ${start.month}월 ${start.day}일 – '
              '${last.month}월 ${last.day}일';
        }
        return '${start.year}년 ${start.month}월 ${start.day}일 – ${last.day}일';
      case ActivityPeriod.month:
        return '${anchor.year}년 ${anchor.month}월';
      case ActivityPeriod.year:
        return '${anchor.year}년';
      case ActivityPeriod.all:
        return '전체 기간';
    }
  }

  static ActivityStats compute({
    required List<RunRecord> records,
    required ActivityPeriod period,
    required DateTime anchor,
  }) {
    final start = periodStart(period, anchor, records: records);
    final end = periodEndExclusive(period, anchor, records: records);
    final inPeriod = records.where((r) {
      final t = r.activityTime;
      return !t.isBefore(start) && t.isBefore(end);
    }).toList()
      ..sort((a, b) => b.activityTime.compareTo(a.activityTime));

    var totalMeters = 0.0;
    var totalSeconds = 0.0;
    for (final r in inPeriod) {
      totalMeters += r.distanceMeters;
      totalSeconds += r.elapsedSeconds;
    }
    final totalKm = totalMeters / 1000.0;
    final pace =
        totalKm >= 0.05 && totalSeconds > 0 ? totalSeconds / totalKm : null;

    return ActivityStats(
      period: period,
      anchor: anchor,
      start: start,
      end: end,
      totalDistanceKm: totalKm,
      runCount: inPeriod.length,
      totalElapsedSeconds: totalSeconds,
      averagePaceSecondsPerKm: pace,
      averageDistancePerRunKm: inPeriod.isEmpty ? null : totalKm / inPeriod.length,
      buckets: buildBuckets(
        period: period,
        start: start,
        end: end,
        anchor: anchor,
        records: inPeriod,
      ),
      records: List<RunRecord>.unmodifiable(inPeriod),
    );
  }

  static List<ActivityBucket> buildBuckets({
    required ActivityPeriod period,
    required DateTime start,
    required DateTime end,
    required DateTime anchor,
    required List<RunRecord> records,
  }) {
    switch (period) {
      case ActivityPeriod.week:
        const names = ['월', '화', '수', '목', '금', '토', '일'];
        return List<ActivityBucket>.generate(7, (i) {
          final day = start.add(Duration(days: i));
          return ActivityBucket(
            label: names[i],
            start: day,
            distanceKm: _sumInRange(records, day, day.add(const Duration(days: 1))),
          );
        });
      case ActivityPeriod.month:
        final days = end.difference(start).inDays;
        return List<ActivityBucket>.generate(days, (i) {
          final day = start.add(Duration(days: i));
          return ActivityBucket(
            label: '${day.day}',
            start: day,
            distanceKm: _sumInRange(records, day, day.add(const Duration(days: 1))),
          );
        });
      case ActivityPeriod.year:
        return List<ActivityBucket>.generate(12, (i) {
          final monthStart = DateTime(start.year, i + 1, 1);
          final monthEnd = DateTime(start.year, i + 2, 1);
          return ActivityBucket(
            label: '${i + 1}월',
            start: monthStart,
            distanceKm: _sumInRange(records, monthStart, monthEnd),
          );
        });
      case ActivityPeriod.all:
        final firstMonth = DateTime(start.year, start.month, 1);
        final lastMonth = DateTime(anchor.year, anchor.month, 1);
        final monthSpan =
            (lastMonth.year - firstMonth.year) * 12 + lastMonth.month - firstMonth.month + 1;
        if (monthSpan > 24) {
          final firstYear = start.year;
          final lastYear = anchor.year;
          return List<ActivityBucket>.generate(lastYear - firstYear + 1, (i) {
            final year = firstYear + i;
            return ActivityBucket(
              label: '$year년',
              start: DateTime(year, 1, 1),
              distanceKm: _sumInRange(
                records,
                DateTime(year, 1, 1),
                DateTime(year + 1, 1, 1),
              ),
            );
          });
        }
        final crossesYear = firstMonth.year != lastMonth.year;
        final buckets = <ActivityBucket>[];
        var m = firstMonth;
        while (!m.isAfter(lastMonth)) {
          final next = DateTime(m.year, m.month + 1, 1);
          buckets.add(
            ActivityBucket(
              label: crossesYear
                  ? '${(m.year % 100).toString().padLeft(2, '0')}.${m.month}'
                  : '${m.month}월',
              start: m,
              distanceKm: _sumInRange(records, m, next),
            ),
          );
          m = next;
        }
        return buckets;
    }
  }

  static double _sumInRange(List<RunRecord> records, DateTime from, DateTime to) {
    var meters = 0.0;
    for (final r in records) {
      final t = r.activityTime;
      if (!t.isBefore(from) && t.isBefore(to)) meters += r.distanceMeters;
    }
    return meters / 1000.0;
  }
}
