import 'dart:math' as math;

/// GPX 트랙의 한 지점.
class RunPoint {
  final double lat;
  final double lon;
  final double ele;
  final DateTime? time;
  final int? hr;
  final int? cadence;

  const RunPoint({
    required this.lat,
    required this.lon,
    this.ele = 0,
    this.time,
    this.hr,
    this.cadence,
  });
}

/// 1km 단위 원형 마커 정보.
class KmMarker {
  final int km;
  final int index;
  final double lat;
  final double lon;

  const KmMarker({
    required this.km,
    required this.index,
    required this.lat,
    required this.lon,
  });
}

/// 파싱이 끝난 러닝 기록 한 개. 누적 거리·시간·방위·페이스가 미리 계산되어 있다.
class RunData {
  final String title;
  final String device;
  final List<RunPoint> points;

  /// 누적 거리(m).
  final List<double> distances;

  /// 시작 시각 기준 경과 시간(초).
  final List<double> elapsed;

  /// 진행 방위(도, 0=북, 시계 방향).
  final List<double> bearings;

  /// 구간 페이스(초/km). 초반 등 계산이 어려운 지점은 null.
  final List<double?> paces;

  /// 1km, 2km, ... 마커.
  final List<KmMarker> kmMarkers;

  final DateTime? startTime;

  const RunData({
    required this.title,
    required this.device,
    required this.points,
    required this.distances,
    required this.elapsed,
    required this.bearings,
    required this.paces,
    required this.kmMarkers,
    this.startTime,
  });

  /// 포인트 목록으로부터 누적 값들을 계산해 [RunData]를 만든다.
  factory RunData.build({
    required List<RunPoint> points,
    required String title,
    required String device,
  }) {
    final n = points.length;
    final distances = List<double>.filled(n, 0);
    final elapsed = List<double>.filled(n, 0);
    final bearings = List<double>.filled(n, 0);

    final timedCount = points.where((p) => p.time != null).length;
    final useTime = n >= 2 && timedCount >= math.max(2, (n * 0.6).floor());

    DateTime? startTime;
    for (final p in points) {
      if (p.time != null) {
        startTime = p.time;
        break;
      }
    }

    for (var i = 1; i < n; i++) {
      final d = haversineMeters(
        points[i - 1].lat,
        points[i - 1].lon,
        points[i].lat,
        points[i].lon,
      );
      // GPS 튐 방지: 한 스텝이 200m를 넘으면 직전 스텝 수준으로 제한한다.
      final step = (i > 1 && d > 200) ? math.min(d, distances[i - 1] / (i - 1)) : d;
      distances[i] = distances[i - 1] + step;

      double dt;
      if (useTime && points[i].time != null && points[i - 1].time != null) {
        dt = points[i].time!.difference(points[i - 1].time!).inMilliseconds / 1000.0;
        if (dt < 0 || dt > 300) dt = 0;
      } else {
        dt = step / 3.0; // 타임스탬프가 없으면 3 m/s(6:00/km)로 가정
      }
      elapsed[i] = elapsed[i - 1] + dt;
    }

    if (elapsed[n - 1] <= 0) {
      for (var i = 0; i < n; i++) {
        elapsed[i] = distances[i] / 3.0;
      }
    }

    // 진행 방위: 약간 앞뒤 지점을 이어 완만하게 계산한다.
    var lastBearing = 0.0;
    for (var i = 0; i < n; i++) {
      final a = math.max(0, i - 2);
      final b = math.min(n - 1, i + 1);
      double bearing = lastBearing;
      if (b > a) {
        final seg = haversineMeters(
          points[a].lat,
          points[a].lon,
          points[b].lat,
          points[b].lon,
        );
        if (seg > 0.5) {
          bearing = initialBearingDegrees(
            points[a].lat,
            points[a].lon,
            points[b].lat,
            points[b].lon,
          );
        }
      }
      bearings[i] = bearing;
      lastBearing = bearing;
    }

    // 페이스: 최근 약 15초 구간의 이동 거리로 계산한다.
    final paces = List<double?>.filled(n, null);
    var w = 0;
    for (var i = 1; i < n; i++) {
      while (w < i - 1 && elapsed[i] - elapsed[w] > 15.0) {
        w++;
      }
      final dd = distances[i] - distances[w];
      final dt = elapsed[i] - elapsed[w];
      if (dd >= 0.5 && dt > 0.5) {
        final pace = dt / (dd / 1000.0);
        paces[i] = pace.clamp(120.0, 1800.0).toDouble();
      } else if (i > 1 && paces[i - 1] != null) {
        paces[i] = paces[i - 1];
      }
    }

    // 1km 마커.
    final markers = <KmMarker>[];
    final totalKm = (distances[n - 1] / 1000.0).floor();
    var nextKm = 1;
    for (var i = 1; i < n && nextKm <= totalKm; i++) {
      while (nextKm <= totalKm && distances[i] >= nextKm * 1000.0) {
        markers.add(
          KmMarker(
            km: nextKm,
            index: i,
            lat: points[i].lat,
            lon: points[i].lon,
          ),
        );
        nextKm++;
      }
    }

    return RunData(
      title: title,
      device: device,
      points: points,
      distances: distances,
      elapsed: elapsed,
      bearings: bearings,
      paces: paces,
      kmMarkers: markers,
      startTime: startTime,
    );
  }

  int get length => points.length;

  double get totalDistance => distances.isEmpty ? 0 : distances.last;

  double get totalElapsed => elapsed.isEmpty ? 0 : elapsed.last;

  double get minEle {
    if (points.isEmpty) return 0;
    var v = points.first.ele;
    for (final p in points) {
      if (p.ele < v) v = p.ele;
    }
    return v;
  }

  double get maxEle {
    if (points.isEmpty) return 0;
    var v = points.first.ele;
    for (final p in points) {
      if (p.ele > v) v = p.ele;
    }
    return v;
  }

  /// 경과 시간(초)에 해당하는 포인트 인덱스 (이진 탐색).
  int indexAtElapsed(double seconds) {
    if (length == 0) return 0;
    if (seconds <= 0) return 0;
    if (seconds >= elapsed.last) return length - 1;
    var lo = 0;
    var hi = length - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) >> 1;
      if (elapsed[mid] <= seconds) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return lo;
  }

  double? paceAt(int index) {
    if (index < 0 || index >= paces.length) return null;
    return paces[index];
  }

  /// 초 → `분:초` (예: 0:37, 28:25, 88:58). 시간은 분으로 이어서 표기한다.
  static String formatDuration(double seconds) {
    final s = (seconds.isFinite && seconds > 0) ? seconds.round() : 0;
    final m = s ~/ 60;
    final r = s % 60;
    return '$m:${r.toString().padLeft(2, '0')}';
  }

  /// 초/km → `분:초` 페이스 표기. 값이 없으면 `0:00`.
  static String formatPace(double? secondsPerKm) {
    if (secondsPerKm == null || !secondsPerKm.isFinite || secondsPerKm <= 0) {
      return '0:00';
    }
    final s = secondsPerKm.round().clamp(0, 5999);
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  /// 초/km → 나이키 런 클럽 스타일 `5'04"`. 값이 없으면 `--`.
  static String formatPaceQuoted(double? secondsPerKm) {
    if (secondsPerKm == null || !secondsPerKm.isFinite || secondsPerKm <= 0) {
      return '--';
    }
    final s = secondsPerKm.round().clamp(0, 5999);
    return "${s ~/ 60}'${(s % 60).toString().padLeft(2, '0')}\"";
  }

  /// 초 → `1:03:20` / `35:24` (1시간 미만은 분:초).
  static String formatDurationClock(double seconds) {
    final s = (seconds.isFinite && seconds > 0) ? seconds.round() : 0;
    final h = s ~/ 3600;
    final m = (s % 3600) ~/ 60;
    final r = s % 60;
    if (h > 0) {
      return '$h:${m.toString().padLeft(2, '0')}:${r.toString().padLeft(2, '0')}';
    }
    return '$m:${r.toString().padLeft(2, '0')}';
  }
}

const double _earthRadiusMeters = 6371000.0;

double _degToRad(double deg) => deg * math.pi / 180.0;

/// 두 좌표 사이의 대원 거리(m).
double haversineMeters(double lat1, double lon1, double lat2, double lon2) {
  final dLat = _degToRad(lat2 - lat1);
  final dLon = _degToRad(lon2 - lon1);
  final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(_degToRad(lat1)) *
          math.cos(_degToRad(lat2)) *
          math.sin(dLon / 2) *
          math.sin(dLon / 2);
  final c = 2 * math.atan2(math.sqrt(a), math.sqrt(math.max(0.0, 1 - a)));
  return _earthRadiusMeters * c;
}

/// (lat1, lon1) → (lat2, lon2) 진행 방위(도, 0~360).
double initialBearingDegrees(double lat1, double lon1, double lat2, double lon2) {
  final phi1 = _degToRad(lat1);
  final phi2 = _degToRad(lat2);
  final dLon = _degToRad(lon2 - lon1);
  final y = math.sin(dLon) * math.cos(phi2);
  final x = math.cos(phi1) * math.sin(phi2) -
      math.sin(phi1) * math.cos(phi2) * math.cos(dLon);
  final deg = math.atan2(y, x) * 180.0 / math.pi;
  return (deg + 360.0) % 360.0;
}
