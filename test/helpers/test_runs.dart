import 'dart:math' as math;

import 'package:run3d/models/run_data.dart';
import 'package:run3d/models/run_record.dart';

/// 통계 · 목록 테스트용 요약 기록 (포인트 없이 거리 · 시간만 있는 기록).
RunRecord summaryRecord({
  required String id,
  required DateTime time,
  double km = 5.0,
  double seconds = 1500,
  String? title,
  double elevation = 0,
  List<RunPoint> points = const [],
}) {
  return RunRecord(
    id: id,
    title: title ?? RunRecord.defaultTitleFor(time),
    device: 'SparkRun',
    createdAt: time.add(const Duration(minutes: 5)),
    startTime: time,
    distanceMeters: km * 1000,
    elapsedSeconds: seconds,
    elevationGainMeters: elevation,
    points: points,
  );
}

/// 위도 방향으로 [km] 만큼 달린 GPS 포인트 60개로 [RunData]를 만든다.
/// (적도 부근 1도 ≈ 111,194.9m)
RunData makeRunData({
  required DateTime start,
  double km = 1.0,
  double seconds = 360,
  String title = '테스트 러닝',
  String device = 'SparkRun',
  double baseEle = 10.0,
  bool risingElevation = false,
}) {
  const metersPerDegree = 6371000.0 * math.pi / 180.0;
  const count = 60;
  final points = <RunPoint>[];
  final dtMs = (seconds * 1000 / (count - 1)).round();
  final latStep = (km * 1000.0 / metersPerDegree) / (count - 1);
  for (var i = 0; i < count; i++) {
    points.add(
      RunPoint(
        lat: 36.0 + latStep * i,
        lon: 129.0,
        ele: baseEle + (risingElevation ? i * 0.5 : 0.0),
        time: start.add(Duration(milliseconds: dtMs * i)),
        hr: 140 + (i % 5),
        cadence: 170 + (i % 3),
      ),
    );
  }
  return RunData.build(points: points, title: title, device: device);
}
