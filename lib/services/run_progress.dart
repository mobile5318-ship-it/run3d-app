import '../models/run_data.dart';
import 'live_run_tracker.dart';
import 'run_coach.dart';

/// 1km 통과 구간 기록 한 줄.
class KmSplit {
  /// 통과한 거리(km).
  final int km;

  /// 이번 1km 구간에 걸린 시간(초).
  final double splitSeconds;

  /// 이 1km 를 통과한 시점의 누적 경과 시간(초).
  final double elapsedSeconds;

  const KmSplit({
    required this.km,
    required this.splitSeconds,
    required this.elapsedSeconds,
  });

  /// 구간 시간 표시. 예: `6:02`
  String get splitLabel => RunData.formatPace(splitSeconds);

  /// 화면 칩 표시. 예: `1 km · 6:02`
  String get chipLabel => '$km km · $splitLabel';

  /// [LiveRunTracker] 의 1km 마커와 경과 시간에서 구간 기록을 만든다.
  static List<KmSplit> fromTracker(LiveRunTracker tracker) {
    return fromMarkers(tracker.kmMarkers, tracker.elapsed);
  }

  /// 1km 마커 목록과 각 지점의 경과 시간 목록에서 구간 기록을 만든다.
  static List<KmSplit> fromMarkers(
    List<KmMarker> markers,
    List<double> elapsed,
  ) {
    final out = <KmSplit>[];
    var previous = 0.0;
    for (final marker in markers) {
      if (marker.index < 0 || marker.index >= elapsed.length) continue;
      final at = elapsed[marker.index];
      out.add(
        KmSplit(
          km: marker.km,
          splitSeconds: at - previous,
          elapsedSeconds: at,
        ),
      );
      previous = at;
    }
    return out;
  }
}

/// 달리기 화면의 '목표 대비 현황' 요약.
///
/// 목표 거리·시간·평균 페이스를 비교해 한 줄 문구들로 정리한다.
class GoalProgress {
  /// 누적 거리(km).
  final double distanceKm;

  /// 목표 거리(km). 목표 코칭이 꺼져 있으면 null.
  final double? targetKm;

  /// 목표 거리 대비 진행률(0~1). 목표 코칭이 꺼져 있으면 null.
  final double? fraction;

  /// 목표까지 남은 거리(km). 목표 코칭이 꺼져 있으면 null.
  final double? remainingKm;

  /// 목표 시간까지 남은 시간(초). 음수면 초과.
  final double? remainingSeconds;

  final bool goalEnabled;
  final bool goalReached;
  final bool overtime;

  /// 누적 거리 · 경과 시간으로 계산한 평균 페이스(초/km).
  final double? averagePaceSecondsPerKm;

  /// 평균 페이스 - 목표 페이스. 음수면 목표보다 빠름.
  final double? paceDeltaSecondsPerKm;

  /// 예: `목표 5.0 km 중 2.10 km` / `목표 5.0 km 달성!` / `자유 러닝 · 2.10 km`
  final String headline;

  /// 예: `남은 거리 2.90 km · 남은 시간 20:00`
  final String detail;

  /// 예: `목표 페이스보다 12초 빠름`
  final String paceText;

  const GoalProgress({
    required this.distanceKm,
    required this.targetKm,
    required this.fraction,
    required this.remainingKm,
    required this.remainingSeconds,
    required this.goalEnabled,
    required this.goalReached,
    required this.overtime,
    required this.averagePaceSecondsPerKm,
    required this.paceDeltaSecondsPerKm,
    required this.headline,
    required this.detail,
    required this.paceText,
  });

  /// 목표 거리 완주 인정 오차(m). (`RunCoach` 와 같은 기준)
  static const double completeToleranceMeters = 25.0;

  static GoalProgress compute({
    required RunGoal goal,
    required bool goalEnabled,
    required double distanceMeters,
    required double elapsedSeconds,
  }) {
    final safeDistance =
        (distanceMeters.isFinite && distanceMeters > 0) ? distanceMeters : 0.0;
    final distanceKm = safeDistance / 1000.0;
    final elapsed =
        (elapsedSeconds.isFinite && elapsedSeconds > 0) ? elapsedSeconds : 0.0;

    double? averagePace;
    if (safeDistance >= 50.0 && elapsed >= 1.0) {
      averagePace = elapsed / (safeDistance / 1000.0);
    }
    final avgText =
        averagePace == null ? '--' : '${RunData.formatPace(averagePace)}/km';

    if (!goalEnabled) {
      return GoalProgress(
        distanceKm: distanceKm,
        targetKm: null,
        fraction: null,
        remainingKm: null,
        remainingSeconds: null,
        goalEnabled: false,
        goalReached: false,
        overtime: false,
        averagePaceSecondsPerKm: averagePace,
        paceDeltaSecondsPerKm: null,
        headline: '자유 러닝 · ${distanceKm.toStringAsFixed(2)} km',
        detail: '경과 ${RunData.formatDuration(elapsed)} · 평균 페이스 $avgText',
        paceText: '목표 코칭 꺼짐',
      );
    }

    final targetKm = goal.targetKm;
    final targetSeconds = goal.targetSeconds;
    final goalReached =
        safeDistance >= targetKm * 1000.0 - completeToleranceMeters;
    final remainingKm = _nonNegative(targetKm - distanceKm);
    final remainingSeconds = targetSeconds - elapsed;
    final overtime = remainingSeconds < 0;
    final fraction = targetKm <= 0
        ? 0.0
        : goalReached
            ? 1.0
            : (distanceKm / targetKm).clamp(0.0, 1.0).toDouble();
    final paceDelta =
        averagePace == null ? null : averagePace - goal.targetPaceSecondsPerKm;

    final String detail;
    if (goalReached) {
      final diff = targetSeconds - elapsed;
      final timeText = RunData.formatDuration(diff.abs());
      if (diff >= 1.0) {
        detail = '목표 시간 ${goal.minutesLabel}보다 $timeText 빨리 완주';
      } else if (diff <= -1.0) {
        detail = '목표 시간 ${goal.minutesLabel}보다 $timeText 늦게 완주';
      } else {
        detail = '목표 시간 ${goal.minutesLabel}에 딱 맞춰 완주';
      }
    } else if (overtime) {
      detail = '목표 시간 초과 +${RunData.formatDuration(-remainingSeconds)} · '
          '남은 거리 ${remainingKm.toStringAsFixed(2)} km';
    } else {
      detail = '남은 거리 ${remainingKm.toStringAsFixed(2)} km · '
          '남은 시간 ${RunData.formatDuration(remainingSeconds)}';
    }

    final String paceText;
    if (paceDelta == null) {
      paceText = '평균 페이스 $avgText';
    } else if (paceDelta.abs() < 2.0) {
      paceText = '목표 페이스 유지';
    } else if (paceDelta < 0) {
      paceText = '목표 페이스보다 ${(-paceDelta).round()}초 빠름';
    } else {
      paceText = '목표 페이스보다 ${paceDelta.round()}초 느림';
    }

    return GoalProgress(
      distanceKm: distanceKm,
      targetKm: targetKm,
      fraction: fraction,
      remainingKm: remainingKm,
      remainingSeconds: remainingSeconds,
      goalEnabled: true,
      goalReached: goalReached,
      overtime: overtime,
      averagePaceSecondsPerKm: averagePace,
      paceDeltaSecondsPerKm: paceDelta,
      headline: goalReached
          ? '목표 ${goal.kmLabel} 달성!'
          : '목표 ${goal.kmLabel} 중 ${distanceKm.toStringAsFixed(2)} km',
      detail: detail,
      paceText: paceText,
    );
  }

  static double _nonNegative(double v) => v.isFinite && v > 0 ? v : 0.0;
}
