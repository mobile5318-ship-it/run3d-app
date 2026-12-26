import '../services/run_progress.dart';
import 'run_data.dart';

/// 앱에 영구 저장되는 러닝 활동 기록 한 건 (v1.6.0).
///
/// 실시간 러닝을 완주·저장하거나 GPX · 헬스 커넥트 기록을 '내 활동에 저장'하면
/// 이 형태로 앱 문서 폴더의 JSON(`activity/run_history.json`)에 누적된다.
/// 앱을 껐다 켜도 기록 · 제목 · 1km 구간 기록이 그대로 유지된다.
class RunRecord {
  /// 칼로리 추정에 쓰는 기본 체중(kg). (별도 프로필이 없어 65kg 기준으로 추정)
  static const double estimateWeightKg = 65.0;
  static const double _kcalPerKgKm = 1.036;

  final String id;
  final String title;
  final String device;

  /// 저장된 시각.
  final DateTime createdAt;

  /// 러닝 시작 시각. 타임스탬프가 없는 GPX 는 null 이며, 이 경우 [createdAt] 을 활동 시각으로 쓴다.
  final DateTime? startTime;

  final double distanceMeters;
  final double elapsedSeconds;
  final double elevationGainMeters;
  final List<RunPoint> points;

  /// 1km 구간 기록. 저장 시점의 정확한(일시정지를 제외한) 경과 시간 기준으로 만들어 둔다.
  final List<KmSplit> splits;

  const RunRecord({
    required this.id,
    required this.title,
    required this.device,
    required this.createdAt,
    this.startTime,
    required this.distanceMeters,
    required this.elapsedSeconds,
    this.elevationGainMeters = 0,
    this.points = const [],
    this.splits = const [],
  });

  /// 재생·표시에 쓰는 활동 시각. 시작 시각이 없으면 저장 시각을 쓴다.
  DateTime get activityTime => startTime ?? createdAt;

  double get distanceKm => distanceMeters / 1000.0;

  /// 평균 페이스(초/km). 거리가 너무 짧거나 시간이 없으면 null.
  double? get averagePaceSecondsPerKm {
    if (distanceMeters < 50 || elapsedSeconds <= 0) return null;
    return elapsedSeconds / (distanceMeters / 1000.0);
  }

  /// 칼로리 추정값. (거리 km × 체중 kg × 1.036)
  int get estimatedCalories {
    final km = distanceKm;
    if (km <= 0) return 0;
    return (km * estimateWeightKg * _kcalPerKgKm).round();
  }

  RunData toRunData({String? title}) {
    if (points.length < 2) {
      return RunData(
        title: title ?? this.title,
        device: device,
        points: const [],
        distances: const [],
        elapsed: const [],
        bearings: const [],
        paces: const [],
        kmMarkers: const [],
        startTime: startTime,
      );
    }
    return RunData.build(
      points: points,
      title: title ?? this.title,
      device: device,
    );
  }

  RunRecord copyWith({String? id, String? title}) {
    return RunRecord(
      id: id ?? this.id,
      title: title ?? this.title,
      device: device,
      createdAt: createdAt,
      startTime: startTime,
      distanceMeters: distanceMeters,
      elapsedSeconds: elapsedSeconds,
      elevationGainMeters: elevationGainMeters,
      points: points,
      splits: splits,
    );
  }

  /// [RunData] 로부터 저장용 기록을 만든다.
  factory RunRecord.fromRunData(
    RunData data, {
    String? id,
    String? title,
    DateTime? createdAt,
  }) {
    final created = createdAt ?? DateTime.now();
    final activity = data.startTime ?? created;
    final trimmed = title?.trim();
    return RunRecord(
      id: id ?? activity.millisecondsSinceEpoch.toString(),
      title: (trimmed != null && trimmed.isNotEmpty)
          ? trimmed
          : defaultTitleFor(activity),
      device: data.device,
      createdAt: created,
      startTime: data.startTime,
      distanceMeters: data.totalDistance,
      elapsedSeconds: data.totalElapsed,
      elevationGainMeters: computeElevationGain(data.points),
      points: List<RunPoint>.unmodifiable(data.points),
      splits: KmSplit.fromMarkers(data.kmMarkers, data.elapsed),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'device': device,
      'createdAt': createdAt.toIso8601String(),
      'startTime': startTime?.toIso8601String(),
      'distanceMeters': distanceMeters,
      'elapsedSeconds': elapsedSeconds,
      'elevationGainMeters': elevationGainMeters,
      'splits': splits
          .map((s) => [s.km, s.splitSeconds, s.elapsedSeconds])
          .toList(),
      'points': points
          .map((p) => [
                p.lat,
                p.lon,
                p.ele,
                p.time?.millisecondsSinceEpoch,
                p.hr,
                p.cadence,
              ])
          .toList(),
    };
  }

  /// JSON 한 건을 읽는다. 형식이 깨졌으면 null.
  static RunRecord? fromJson(Map<String, dynamic> json) {
    try {
      final id = json['id'];
      final createdAtRaw = json['createdAt'];
      if (id is! String || createdAtRaw is! String) return null;
      final createdAt = DateTime.tryParse(createdAtRaw);
      if (createdAt == null) return null;

      final startRaw = json['startTime'];
      final startTime = startRaw is String ? DateTime.tryParse(startRaw) : null;

      final points = <RunPoint>[];
      final rawPoints = json['points'];
      if (rawPoints is List) {
        for (final raw in rawPoints) {
          if (raw is! List || raw.length < 3) continue;
          final lat = _asDouble(raw[0]);
          final lon = _asDouble(raw[1]);
          if (lat == null || lon == null) continue;
          final ele = _asDouble(raw[2]) ?? 0;
          final t = raw.length > 3 ? _asInt(raw[3]) : null;
          final hr = raw.length > 4 ? _asInt(raw[4]) : null;
          final cad = raw.length > 5 ? _asInt(raw[5]) : null;
          points.add(
            RunPoint(
              lat: lat,
              lon: lon,
              ele: ele,
              time: t == null ? null : DateTime.fromMillisecondsSinceEpoch(t),
              hr: hr,
              cadence: cad,
            ),
          );
        }
      }

      final splits = <KmSplit>[];
      final rawSplits = json['splits'];
      if (rawSplits is List) {
        for (final raw in rawSplits) {
          if (raw is! List || raw.length < 3) continue;
          final km = _asInt(raw[0]);
          final split = _asDouble(raw[1]);
          final elapsed = _asDouble(raw[2]);
          if (km == null || split == null || elapsed == null) continue;
          splits.add(
            KmSplit(
              km: km,
              splitSeconds: split,
              elapsedSeconds: elapsed,
            ),
          );
        }
      }

      final distance = _asDouble(json['distanceMeters']) ?? 0;
      final elapsed = _asDouble(json['elapsedSeconds']) ?? 0;
      final elevation = _asDouble(json['elevationGainMeters']) ?? 0;
      final titleRaw = json['title'];
      final deviceRaw = json['device'];

      return RunRecord(
        id: id,
        title: (titleRaw is String && titleRaw.trim().isNotEmpty)
            ? titleRaw.trim()
            : defaultTitleFor(startTime ?? createdAt),
        device: deviceRaw is String && deviceRaw.isNotEmpty ? deviceRaw : 'SparkRun',
        createdAt: createdAt,
        startTime: startTime,
        distanceMeters: distance,
        elapsedSeconds: elapsed,
        elevationGainMeters: elevation,
        points: List<RunPoint>.unmodifiable(points),
        splits: List<KmSplit>.unmodifiable(splits),
      );
    } catch (_) {
      return null;
    }
  }

  static double? _asDouble(Object? v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v);
    return null;
  }

  static int? _asInt(Object? v) {
    if (v is int) return v;
    if (v is num) return v.round();
    if (v is String) return int.tryParse(v);
    return null;
  }

  /// 기본 제목: `화요일 아침 러닝` · `금요일 오후 러닝` 처럼 요일 + 시간대 + 러닝.
  static String defaultTitleFor(DateTime time) {
    const weekdays = ['월요일', '화요일', '수요일', '목요일', '금요일', '토요일', '일요일'];
    final weekday = weekdays[(time.weekday - 1).clamp(0, 6)];
    final hour = time.hour;
    final String slot;
    if (hour >= 5 && hour < 12) {
      slot = '아침';
    } else if (hour >= 12 && hour < 18) {
      slot = '오후';
    } else if (hour >= 18 && hour < 22) {
      slot = '저녁';
    } else {
      slot = '밤';
    }
    return '$weekday $slot 러닝';
  }

  /// 고도 상승(m): 직전 지점보다 0.5m 이상 높아진 구간의 합.
  static double computeElevationGain(List<RunPoint> points) {
    if (points.length < 2) return 0;
    var gain = 0.0;
    var previous = points.first.ele;
    for (var i = 1; i < points.length; i++) {
      final ele = points[i].ele;
      final delta = ele - previous;
      if (delta >= 0.5) gain += delta;
      previous = ele;
    }
    return gain;
  }

  /// 상세 화면용 날짜·시각 표기: `2026. 12. 8. - 05:33`.
  static String formatDateTimeLabel(DateTime t) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${t.year}. ${t.month}. ${t.day}. - ${two(t.hour)}:${two(t.minute)}';
  }
}
