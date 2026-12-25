import 'package:flutter_test/flutter_test.dart';
import 'package:run3d/models/run_data.dart';
import 'package:run3d/services/run_coach.dart';
import 'package:run3d/services/run_progress.dart';

void main() {
  group('GoalProgress 계산', () {
    test('목표 코칭이 켜져 있으면 진행률 · 남은 거리 · 남은 시간을 계산한다', () {
      const goal = RunGoal(targetKm: 5.0, targetMinutes: 30.0);
      final progress = GoalProgress.compute(
        goal: goal,
        goalEnabled: true,
        distanceMeters: 2100,
        elapsedSeconds: 720, // 2.1km 를 12분 → 5:43/km (목표 6:00 보다 빠름)
      );

      expect(progress.goalEnabled, true);
      expect(progress.distanceKm, closeTo(2.1, 1e-9));
      expect(progress.targetKm, 5.0);
      expect(progress.fraction, closeTo(0.42, 1e-9));
      expect(progress.remainingKm, closeTo(2.9, 1e-9));
      expect(progress.remainingSeconds, closeTo(1080, 1e-9));
      expect(progress.goalReached, false);
      expect(progress.overtime, false);
      expect(progress.headline, '목표 5.0 km 중 2.10 km');
      expect(progress.detail, '남은 거리 2.90 km · 남은 시간 18:00');
      expect(progress.averagePaceSecondsPerKm, closeTo(342.857, 0.01));
      expect(progress.paceDeltaSecondsPerKm!, lessThan(0));
      expect(progress.paceText, startsWith('목표 페이스보다 '));
      expect(progress.paceText, endsWith('초 빠름'));
    });

    test('평균 페이스가 목표와 비슷하면 유지로 표시한다', () {
      const goal = RunGoal(targetKm: 5.0, targetMinutes: 30.0); // 360초/km
      final progress = GoalProgress.compute(
        goal: goal,
        goalEnabled: true,
        distanceMeters: 1000,
        elapsedSeconds: 360, // 정확히 6:00/km
      );
      expect(progress.paceText, '목표 페이스 유지');
    });

    test('목표보다 느리면 "느림"으로 표시한다', () {
      const goal = RunGoal(targetKm: 5.0, targetMinutes: 30.0);
      final progress = GoalProgress.compute(
        goal: goal,
        goalEnabled: true,
        distanceMeters: 1000,
        elapsedSeconds: 480, // 8:00/km → 120초 느림
      );
      expect(progress.paceText, '목표 페이스보다 120초 느림');
      expect(progress.paceDeltaSecondsPerKm, closeTo(120, 1e-9));
    });

    test('목표 거리(25m 오차)를 넘기면 달성으로 표시한다', () {
      const goal = RunGoal(targetKm: 5.0, targetMinutes: 30.0);
      final progress = GoalProgress.compute(
        goal: goal,
        goalEnabled: true,
        distanceMeters: 4990, // 5.0km - 10m
        elapsedSeconds: 1740, // 29:00 → 60초 빠름
      );
      expect(progress.goalReached, true);
      expect(progress.fraction, 1.0);
      expect(progress.headline, '목표 5.0 km 달성!');
      expect(progress.detail, '목표 시간 30분보다 1:00 빨리 완주');
    });

    test('목표 시간을 넘기면 초과 시간을 표시한다', () {
      const goal = RunGoal(targetKm: 5.0, targetMinutes: 30.0);
      final progress = GoalProgress.compute(
        goal: goal,
        goalEnabled: true,
        distanceMeters: 4000,
        elapsedSeconds: 1980, // 33분 → 3분 초과
      );
      expect(progress.goalReached, false);
      expect(progress.overtime, true);
      expect(progress.remainingSeconds, isNegative);
      expect(progress.detail, '목표 시간 초과 +3:00 · 남은 거리 1.00 km');
    });

    test('목표 코칭이 꺼져 있으면 자유 러닝으로 표시한다', () {
      const goal = RunGoal(targetKm: 5.0, targetMinutes: 30.0);
      final progress = GoalProgress.compute(
        goal: goal,
        goalEnabled: false,
        distanceMeters: 2100,
        elapsedSeconds: 720,
      );
      expect(progress.goalEnabled, false);
      expect(progress.targetKm, isNull);
      expect(progress.fraction, isNull);
      expect(progress.headline, '자유 러닝 · 2.10 km');
      expect(progress.detail, '경과 12:00 · 평균 페이스 5:43/km');
      expect(progress.paceText, '목표 코칭 꺼짐');
    });

    test('거의 달리지 않았을 때도 예외 없이 표시 문구를 만든다', () {
      const goal = RunGoal();
      final progress = GoalProgress.compute(
        goal: goal,
        goalEnabled: true,
        distanceMeters: 0,
        elapsedSeconds: 0,
      );
      expect(progress.distanceKm, 0);
      expect(progress.fraction, 0);
      expect(progress.averagePaceSecondsPerKm, isNull);
      expect(progress.paceText, '평균 페이스 --');
      expect(progress.detail, '남은 거리 5.00 km · 남은 시간 30:00');
    });

    test('음수 · NaN 입력도 0 으로 다룬다', () {
      const goal = RunGoal();
      final progress = GoalProgress.compute(
        goal: goal,
        goalEnabled: true,
        distanceMeters: double.nan,
        elapsedSeconds: -10,
      );
      expect(progress.distanceKm, 0);
      expect(progress.remainingKm, 5.0);
      expect(progress.overtime, false);
    });
  });

  group('KmSplit 1km 구간 기록', () {
    test('마커와 경과 시간에서 구간 시간과 칩 문구를 만든다', () {
      final markers = [
        const KmMarker(km: 1, index: 1, lat: 36.0, lon: 129.0),
        const KmMarker(km: 2, index: 3, lat: 36.1, lon: 129.1),
      ];
      final elapsed = [0.0, 372.0, 700.0, 730.0]; // 1km 6:12, 2km 5:58

      final splits = KmSplit.fromMarkers(markers, elapsed);
      expect(splits.length, 2);
      expect(splits[0].km, 1);
      expect(splits[0].splitSeconds, 372.0);
      expect(splits[0].splitLabel, '6:12');
      expect(splits[0].chipLabel, '1 km · 6:12');
      expect(splits[1].km, 2);
      expect(splits[1].splitSeconds, 358.0);
      expect(splits[1].chipLabel, '2 km · 5:58');
      expect(splits[1].elapsedSeconds, 730.0);
    });

    test('마커가 없으면 빈 목록이고, 범위를 벗어난 마커는 건너뛴다', () {
      expect(KmSplit.fromMarkers(const [], const [0.0]), isEmpty);
      final splits = KmSplit.fromMarkers(
        const [KmMarker(km: 1, index: 5, lat: 0, lon: 0)],
        const [0.0, 10.0],
      );
      expect(splits, isEmpty);
    });
  });
}
