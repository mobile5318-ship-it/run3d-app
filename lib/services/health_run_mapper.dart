import '../models/health_session.dart';
import '../models/run_data.dart';

/// Health Connect 운동 기록을 3D 재생용으로 바꾸지 못할 때의 예외.
class HealthRunException implements Exception {
  final String message;

  const HealthRunException(this.message);

  @override
  String toString() => message;
}

/// Health Connect의 운동 세션·GPS 경로·심박·속도 시계열을 Run3D의 [RunData]로 변환한다.
class HealthRunMapper {
  HealthRunMapper._();

  /// GPS 경로가 없는 운동(실내 러닝 등)에 보여 줄 친절한 안내 문구.
  static const String noRouteMessage =
      '이 운동에는 GPS 경로가 없어요.\n'
      '실내 러닝(트레드밀)·실내 자전거처럼 위치 기록이 없는 운동은 3D 지도로 재생할 수 없습니다.\n'
      'GPS가 기록된 다른 운동을 선택해 주세요.';

  static const int _hrMaxGapMs = 30000; // 심박 표본을 지점에 붙일 최대 간격
  static const int _speedMaxGapMs = 15000; // 속도 표본을 지점에 붙일 최대 간격

  /// [route]가 2개 지점 미만이면 [HealthRunException]을 던진다.
  static RunData map({
    required HealthSession session,
    required List<HealthRoutePoint> route,
    List<HealthHeartRateSample> heartRates = const [],
    List<HealthSpeedSample> speeds = const [],
  }) {
    final valid = route
        .where((p) =>
            p.lat.isFinite &&
            p.lon.isFinite &&
            p.lat.abs() <= 90 &&
            p.lon.abs() <= 180)
        .toList()
      ..sort((a, b) => a.timeMs.compareTo(b.timeMs));

    // 같은 시각의 중복 지점은 하나만 남긴다.
    final points0 = <HealthRoutePoint>[];
    for (final p in valid) {
      if (points0.isNotEmpty && points0.last.timeMs == p.timeMs) continue;
      points0.add(p);
    }
    if (points0.length < 2) {
      throw const HealthRunException(noRouteMessage);
    }

    final hrSamples = [...heartRates]..sort((a, b) => a.timeMs.compareTo(b.timeMs));
    final speedSamples = speeds
        .where((s) => s.metersPerSecond.isFinite && s.metersPerSecond > 0)
        .toList()
      ..sort((a, b) => a.timeMs.compareTo(b.timeMs));

    final runPoints = <RunPoint>[];
    for (final p in points0) {
      final hr = _nearest(
        hrSamples,
        (s) => s.timeMs,
        p.timeMs,
        _hrMaxGapMs,
      );
      runPoints.add(
        RunPoint(
          lat: p.lat,
          lon: p.lon,
          ele: p.ele.isFinite ? p.ele : 0,
          time: DateTime.fromMillisecondsSinceEpoch(p.timeMs),
          hr: hr?.bpm,
        ),
      );
    }

    final base = RunData.build(
      points: runPoints,
      title: buildTitle(session),
      device: session.sourceApp,
    );

    if (speedSamples.isEmpty) return base;

    // SpeedRecord(운동 앱이 측정한 속도)가 있으면 GPS 거리로 계산한 페이스보다 정확하므로,
    // 각 지점 시각과 가까운 속도 표본(15초 이내)으로 페이스를 보정한다.
    final paces = List<double?>.from(base.paces);
    for (var i = 0; i < points0.length; i++) {
      final speed = _nearest(
        speedSamples,
        (s) => s.timeMs,
        points0[i].timeMs,
        _speedMaxGapMs,
      );
      if (speed == null) continue;
      paces[i] = (1000.0 / speed.metersPerSecond).clamp(120.0, 1800.0).toDouble();
    }

    return RunData(
      title: base.title,
      device: base.device,
      points: base.points,
      distances: base.distances,
      elapsed: base.elapsed,
      bearings: base.bearings,
      paces: paces,
      kmMarkers: base.kmMarkers,
      startTime: base.startTime,
    );
  }

  /// 세션 제목으로 `yyyy.MM.dd {제목}` 형태의 헤더 제목을 만든다.
  static String buildTitle(HealthSession session) {
    final st = session.startTime;
    String two(int v) => v.toString().padLeft(2, '0');
    final prefix = '${st.year}.${two(st.month)}.${two(st.day)}';
    final name = session.title.isNotEmpty ? session.title : session.exerciseLabel;
    if (RegExp(r'^\d{4}[.\-/]\d{1,2}[.\-/]\d{1,2}').hasMatch(name)) {
      return name;
    }
    return '$prefix $name';
  }

  static T? _nearest<T>(
    List<T> samples,
    int Function(T) timeOf,
    int targetMs,
    int maxGapMs,
  ) {
    if (samples.isEmpty) return null;
    var lo = 0;
    var hi = samples.length - 1;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (timeOf(samples[mid]) < targetMs) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    var best = samples[lo];
    var bestDiff = (timeOf(best) - targetMs).abs();
    if (lo > 0) {
      final prev = samples[lo - 1];
      final diff = (timeOf(prev) - targetMs).abs();
      if (diff < bestDiff) {
        best = prev;
        bestDiff = diff;
      }
    }
    if (bestDiff > maxGapMs) return null;
    return best;
  }
}
