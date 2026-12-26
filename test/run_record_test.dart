import 'package:flutter_test/flutter_test.dart';
import 'package:run3d/models/run_data.dart';
import 'package:run3d/models/run_record.dart';

import 'helpers/test_runs.dart';

void main() {
  group('RunRecord (v1.6.0 활동 기록)', () {
    test('RunData 로부터 기본 제목 · 거리 · 시간 · 칼로리 · 구간을 만든다', () {
      final start = DateTime(2026, 12, 25, 15, 20); // 금요일 오후
      final data = makeRunData(start: start, km: 2.0, seconds: 720);
      final record = RunRecord.fromRunData(
        data,
        createdAt: start.add(const Duration(minutes: 1)),
      );

      expect(record.title, '금요일 오후 러닝');
      expect(record.id, start.millisecondsSinceEpoch.toString());
      expect(record.activityTime, start);
      expect(record.distanceKm, closeTo(2.0, 0.01));
      expect(record.elapsedSeconds, closeTo(720, 1.5));
      expect(record.averagePaceSecondsPerKm, closeTo(360, 1.0));
      expect(RunData.formatPaceQuoted(record.averagePaceSecondsPerKm), "6'00\"");
      // 65kg × 2.0km × 1.036 = 134.68 → 135 kcal
      expect(record.estimatedCalories, 135);
      expect(record.splits.map((s) => s.km).toList(), [1, 2]);
      // 1km 마커는 1km를 넘어선 GPS 지점(30번째 지점, 366초)에서 기록된다.
      expect(record.splits.first.splitSeconds, closeTo(366, 2));
      expect(record.splits.last.elapsedSeconds, closeTo(720, 2));
    });

    test('기본 제목은 요일 + 시간대 + 러닝', () {
      expect(RunRecord.defaultTitleFor(DateTime(2026, 12, 8, 5, 33)),
          '화요일 아침 러닝');
      expect(RunRecord.defaultTitleFor(DateTime(2026, 12, 25, 15, 20)),
          '금요일 오후 러닝');
      expect(RunRecord.defaultTitleFor(DateTime(2026, 12, 26, 19, 5)),
          '토요일 저녁 러닝');
      expect(RunRecord.defaultTitleFor(DateTime(2026, 12, 27, 23, 10)),
          '일요일 밤 러닝');
      expect(RunRecord.defaultTitleFor(DateTime(2026, 12, 28, 2, 0)),
          '월요일 밤 러닝');
    });

    test('고도 상승은 0.5m 이상 오른 구간의 합이다', () {
      const points = [
        RunPoint(lat: 0, lon: 0, ele: 0),
        RunPoint(lat: 0, lon: 0, ele: 3.0), // +3.0
        RunPoint(lat: 0, lon: 0, ele: 2.8), // -0.2
        RunPoint(lat: 0, lon: 0, ele: 10.2), // +7.4
        RunPoint(lat: 0, lon: 0, ele: 10.0), // -0.2
        RunPoint(lat: 0, lon: 0, ele: 10.3), // +0.3 (0.5 미만 → 제외)
      ];
      expect(RunRecord.computeElevationGain(points), closeTo(10.4, 0.001));
    });

    test('JSON 으로 저장하고 다시 읽어도 기록이 유지된다', () {
      final start = DateTime(2026, 12, 20, 9, 0);
      final data = makeRunData(
        start: start,
        km: 1.5,
        seconds: 540,
        risingElevation: true,
      );
      final record = RunRecord.fromRunData(
        data,
        title: '아침 한강 러닝',
        createdAt: start.add(const Duration(minutes: 2)),
      );

      final restored = RunRecord.fromJson(record.toJson());
      expect(restored, isNotNull);
      expect(restored!.id, record.id);
      expect(restored.title, '아침 한강 러닝');
      expect(restored.device, 'SparkRun');
      expect(restored.startTime, start);
      expect(restored.createdAt, start.add(const Duration(minutes: 2)));
      expect(restored.distanceMeters, closeTo(record.distanceMeters, 0.001));
      expect(restored.elapsedSeconds, closeTo(record.elapsedSeconds, 0.001));
      expect(restored.elevationGainMeters,
          closeTo(record.elevationGainMeters, 0.001));
      expect(restored.points.length, record.points.length);
      expect(restored.points.first.lat, record.points.first.lat);
      expect(restored.points.first.cadence, record.points.first.cadence);
      expect(restored.splits.length, record.splits.length);
      expect(restored.splits.first.splitSeconds,
          closeTo(record.splits.first.splitSeconds, 0.001));
    });

    test('날짜 표기는 `2026. 12. 8. - 05:33` 형식이다', () {
      expect(
        RunRecord.formatDateTimeLabel(DateTime(2026, 12, 8, 5, 33)),
        '2026. 12. 8. - 05:33',
      );
    });

    test('formatDurationClock 은 1시간 이상이면 h:mm:ss, 미만이면 m:ss', () {
      expect(RunData.formatDurationClock(3800), '1:03:20');
      expect(RunData.formatDurationClock(2124), '35:24');
      expect(RunData.formatDurationClock(59), '0:59');
    });
  });
}
