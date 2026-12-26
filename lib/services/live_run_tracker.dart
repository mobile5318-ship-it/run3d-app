import 'package:intl/intl.dart';
import 'package:xml/xml.dart';

import '../models/run_data.dart';

/// 실시간 GPS 측정값 한 건.
///
/// `geolocator`의 [Position]에서 필요한 값만 옮겨 담는다.
/// (테스트에서는 [Position] 없이 이 값만 직접 넣어 검증한다.)
class LiveSample {
  final double lat;
  final double lon;
  final double ele;
  final double accuracy;
  final DateTime time;

  /// 기기가 알려 준 진행 방향(도, 0=북). 없으면 null.
  final double? heading;

  /// 기기가 알려 준 속도(m/s). 참고용.
  final double? speed;
  final int? hr;
  final int? cadence;

  const LiveSample({
    required this.lat,
    required this.lon,
    required this.time,
    this.ele = 0,
    this.accuracy = 0,
    this.heading,
    this.speed,
    this.hr,
    this.cadence,
  });
}

/// 일시정지 상태.
///
/// - [manual]: 사용자가 일시정지 버튼을 직접 눌러 멈춤. 다시 움직여도 자동으로 재개하지 않는다.
/// - [auto]: 3초 이상 멈춰 있어 자동으로 일시정지됨. 다시 움직이면 자동으로 이어서 달린다.
enum LivePauseMode {
  /// 달리는 중 (일시정지 아님).
  none,

  /// 사용자가 직접 일시정지 버튼을 눌러 멈춤 — 자동으로 다시 시작하지 않는다.
  manual,

  /// 3초 이상 멈춰 있어 자동으로 일시정지됨 — 다시 움직이면 자동으로 이어서 달린다.
  auto,
}

/// 측정값을 받아들이지 않은 이유.
enum LiveRejectReason {
  /// 위도·경도가 유효 범위를 벗어남.
  invalidCoordinate,

  /// GPS 정확도가 기준(25m)보다 나쁨.
  poorAccuracy,

  /// 직전 승인 지점과 시각이 같거나 이전.
  duplicateTime,

  /// 직전 승인 지점에서 초속 12m를 넘는 비정상 점프.
  spike,

  /// 일시정지 중에 들어온 측정값.
  paused,
}

/// [LiveRunTracker.addPosition]의 결과.
class LivePointResult {
  final bool accepted;
  final LiveRejectReason? reason;

  /// 직전 승인 지점과의 거리(m).
  final double? distanceMeters;

  /// 직전 승인 지점에서 계산한 속도(m/s).
  final double? speedMps;

  const LivePointResult._({
    required this.accepted,
    this.reason,
    this.distanceMeters,
    this.speedMps,
  });

  const LivePointResult.accepted({double? distanceMeters, double? speedMps})
      : this._(
          accepted: true,
          distanceMeters: distanceMeters,
          speedMps: speedMps,
        );

  const LivePointResult.rejected(
    LiveRejectReason reason, {
    double? distanceMeters,
    double? speedMps,
  }) : this._(
          accepted: false,
          reason: reason,
          distanceMeters: distanceMeters,
          speedMps: speedMps,
        );
}

/// 실시간 GPS 러닝 추적기.
///
/// - GPS 정확도가 25m보다 나쁜 측정값을 버린다.
/// - 직전 승인 지점에서 초속 12m를 넘는 비정상 점프(스파이크)를 버린다.
/// - 승인된 지점마다 누적 거리 · 경과 시간(일시정지 제외) · 방위 ·
///   최근 15초 페이스 · 1km 마커를 계산한다.
/// - 3초 이상 멈춰 있으면 자동 일시정지(auto)하고, 다시 움직이면 자동으로 이어서 달린다.
///   사용자가 직접 누른 일시정지(manual)는 자동으로 재개하지 않는다.
/// - 기록을 GPX 1.1 문자열로 내보낸다.
class LiveRunTracker {
  /// 허용하는 최대 GPS 정확도(미터). 이 값보다 크면 버린다.
  static const double maxAccuracyMeters = 25.0;

  /// 허용하는 최대 이동 속도(초속 미터). 이 값보다 빠르면 비정상 점프로 버린다.
  static const double maxSpeedMetersPerSecond = 12.0;

  /// 페이스 계산에 쓰는 최근 구간(초).
  static const double paceWindowSeconds = 15.0;

  static const double _minPaceSecondsPerKm = 120.0;
  static const double _maxPaceSecondsPerKm = 1800.0;
  static const double _bearingMinMoveMeters = 0.75;

  /// 자동 일시정지: 이 속도(m/s)보다 느린 상태가 [autoPauseDelay] 이상 이어지면 멈춘 것으로 본다.
  static const double autoPauseSpeedThresholdMps = 0.8;

  /// 자동 일시정지까지 기다리는 시간. (나이키 런과 같은 3초)
  static const Duration autoPauseDelay = Duration(seconds: 3);

  /// 자동 재개: 정지 지점에서 이만큼(m) 이상 떨어지고 [autoResumeSpeedThresholdMps] 이상으로
  /// 움직이면 GPS 지터와 구분해 다시 달리는 것으로 본다.
  static const double autoResumeMinDistanceMeters = 4.0;
  static const double autoResumeSpeedThresholdMps = 0.8;

  final List<RunPoint> _points = <RunPoint>[];
  final List<double> _distances = <double>[];
  final List<double> _elapsed = <double>[];
  final List<double> _bearings = <double>[];
  final List<double?> _paces = <double?>[];
  final List<KmMarker> _kmMarkers = <KmMarker>[];

  DateTime? _startTime;
  DateTime? _activeSince;
  Duration _accumulated = Duration.zero;
  double _lastBearing = 0;
  int _nextKm = 1;
  int _paceWindowStart = 0;

  /// 일시정지 상태 (none / manual / auto).
  LivePauseMode _pauseMode = LivePauseMode.none;

  /// 마지막으로 '움직였다'고 판단한 측정 시각. 이 시각에서 [autoPauseDelay]가 지나면 자동 일시정지.
  DateTime? _lastMovementAt;

  /// 마지막으로 처리한(승인 여부와 무관한) 유효 측정 시각. 자동 일시정지 중 재개 판정에 쓴다.
  DateTime? _lastSampleAt;

  /// 자동 일시정지가 시작된 시각.
  DateTime? _autoPausedAt;

  /// 연속으로 '움직임'으로 판정된 측정값 수. 한 번의 GPS 지터로 멈춤 시계가 리셋되지 않게 한다.
  int _movingStreak = 0;

  /// 버린 측정값 개수 (디버그·테스트 확인용).
  int rejectedPoorAccuracy = 0;
  int rejectedSpikes = 0;
  int rejectedDuplicates = 0;

  bool get isStarted => _startTime != null;

  bool get isPaused => _startTime != null && _activeSince == null;

  /// 일시정지 상태 (none · manual · auto).
  LivePauseMode get pauseMode => _pauseMode;

  /// 3초 이상 멈춰 자동으로 일시정지된 상태.
  bool get isAutoPaused => _pauseMode == LivePauseMode.auto;

  /// 사용자가 직접 버튼을 눌러 일시정지한 상태. 자동으로 재개되지 않는다.
  bool get isManualPaused => _pauseMode == LivePauseMode.manual;

  /// 자동 일시정지가 시작된 시각. 아직 자동 일시정지가 아니면 null.
  DateTime? get autoPausedAt => _autoPausedAt;

  bool get isEmpty => _points.isEmpty;

  int get length => _points.length;

  List<RunPoint> get points => List<RunPoint>.unmodifiable(_points);

  List<double> get distances => List<double>.unmodifiable(_distances);

  List<double> get elapsed => List<double>.unmodifiable(_elapsed);

  List<double> get bearings => List<double>.unmodifiable(_bearings);

  List<double?> get paces => List<double?>.unmodifiable(_paces);

  List<KmMarker> get kmMarkers => List<KmMarker>.unmodifiable(_kmMarkers);

  DateTime? get startTime => _startTime;

  RunPoint? get lastPoint => _points.isEmpty ? null : _points.last;

  double get totalDistance => _distances.isEmpty ? 0 : _distances.last;

  double get totalElapsed => _elapsed.isEmpty ? 0 : _elapsed.last;

  double get currentBearing => _bearings.isEmpty ? _lastBearing : _bearings.last;

  /// 최근 15초 구간으로 계산한 현재 페이스(초/km). 계산 전이면 null.
  double? get currentPace => _paces.isEmpty ? null : _paces.last;

  /// 측정을 시작한다. (새 기록으로 초기화)
  void start(DateTime now) {
    _points.clear();
    _distances.clear();
    _elapsed.clear();
    _bearings.clear();
    _paces.clear();
    _kmMarkers.clear();
    _startTime = now;
    _activeSince = now;
    _accumulated = Duration.zero;
    _lastBearing = 0;
    _nextKm = 1;
    _paceWindowStart = 0;
    _pauseMode = LivePauseMode.none;
    _lastMovementAt = null;
    _lastSampleAt = null;
    _autoPausedAt = null;
    _movingStreak = 0;
    rejectedPoorAccuracy = 0;
    rejectedSpikes = 0;
    rejectedDuplicates = 0;
  }

  /// 사용자가 직접 누른 일시정지: 지금까지의 진행 시간을 누적하고 경과 시간을 멈춘다.
  /// 이 상태에서는 다시 움직여도 자동으로 재개하지 않는다.
  void pause(DateTime now) {
    if (_startTime == null) return;
    if (_pauseMode != LivePauseMode.none) return;
    final activeSince = _activeSince;
    if (activeSince != null && now.isAfter(activeSince)) {
      _accumulated += now.difference(activeSince);
    }
    _activeSince = null;
    _pauseMode = LivePauseMode.manual;
  }

  /// 일시정지에서 다시 시작한다. (경과 시간이 끊긴 시간을 건너뛴다)
  /// 수동 · 자동 일시정지 모두 이 호출로 이어서 달린다.
  void resume(DateTime now) {
    if (_pauseMode == LivePauseMode.none && _activeSince != null) return;
    if (_startTime == null) {
      start(now);
      return;
    }
    _pauseMode = LivePauseMode.none;
    _autoPausedAt = null;
    _activeSince = now;
    _lastMovementAt = now;
    _lastSampleAt = now;
    _movingStreak = 0;
  }

  /// [now] 기준으로 3초 이상 멈춰 있었으면 자동 일시정지한다.
  ///
  /// GPS는 멈추면 새 측정값이 오지 않을 수 있어, 화면의 주기 타이머가 이 메서드를 불러
  /// 시간 경과만으로 자동 일시정지를 감지한다. 자동 일시정지하면 true.
  /// 수동 일시정지 중이거나 아직 측정값이 없으면 아무것도 하지 않는다.
  bool checkAutoPause(DateTime now) {
    if (_startTime == null || _pauseMode != LivePauseMode.none) return false;
    final lastMovement = _lastMovementAt;
    if (lastMovement == null) return false;
    final pauseAt = lastMovement.add(autoPauseDelay);
    if (now.isBefore(pauseAt)) return false;
    _enterAutoPause(pauseAt);
    return true;
  }

  /// 자동 일시정지: [at] 시점까지의 진행 시간만 누적하고 경과 시간을 멈춘다.
  void _enterAutoPause(DateTime at) {
    final activeSince = _activeSince;
    if (activeSince == null) return;
    var pauseAt = at;
    if (pauseAt.isBefore(activeSince)) pauseAt = activeSince;
    if (pauseAt.isAfter(activeSince)) {
      _accumulated += pauseAt.difference(activeSince);
    }
    _activeSince = null;
    _pauseMode = LivePauseMode.auto;
    _autoPausedAt = pauseAt;
  }

  /// [now] 시점의 경과 시간(초). 일시정지한 시간은 제외한다.
  double elapsedAt(DateTime now) {
    final activeSince = _activeSince;
    var ms = _accumulated.inMilliseconds;
    if (activeSince != null && now.isAfter(activeSince)) {
      ms += now.difference(activeSince).inMilliseconds;
    }
    if (ms < 0) ms = 0;
    return ms / 1000.0;
  }

  /// GPS 측정값 한 건을 필터링해 기록에 추가한다.
  ///
  /// [LivePointResult.accepted]가 false이면 이유([LivePointResult.reason])를
  /// 담고 기록은 바뀌지 않는다.
  LivePointResult addPosition(LiveSample sample) {
    if (!sample.lat.isFinite ||
        !sample.lon.isFinite ||
        sample.lat.abs() > 90 ||
        sample.lon.abs() > 180) {
      return const LivePointResult.rejected(LiveRejectReason.invalidCoordinate);
    }

    if (_startTime == null) {
      start(sample.time);
    }
    // 사용자가 직접 누른 일시정지는 다시 움직여도 자동으로 재개하지 않는다.
    if (_pauseMode == LivePauseMode.manual) {
      return const LivePointResult.rejected(LiveRejectReason.paused);
    }

    if (sample.accuracy.isFinite && sample.accuracy > maxAccuracyMeters) {
      rejectedPoorAccuracy++;
      return const LivePointResult.rejected(LiveRejectReason.poorAccuracy);
    }

    final ele = sample.ele.isFinite ? sample.ele : 0.0;
    final timestamp = sample.time;

    if (_points.isEmpty) {
      final heading = _validHeading(sample.heading);
      _lastBearing = heading ?? 0;
      _points.add(
        RunPoint(
          lat: sample.lat,
          lon: sample.lon,
          ele: ele,
          time: timestamp,
          hr: sample.hr,
          cadence: sample.cadence,
        ),
      );
      _distances.add(0);
      _elapsed.add(elapsedAt(timestamp));
      _bearings.add(_lastBearing);
      _paces.add(null);
      _lastMovementAt = timestamp;
      _lastSampleAt = timestamp;
      _movingStreak = 0;
      return const LivePointResult.accepted(distanceMeters: 0);
    }

    final last = _points.last;
    final dtMs = timestamp.difference(last.time!).inMilliseconds;
    if (dtMs <= 0) {
      rejectedDuplicates++;
      return const LivePointResult.rejected(LiveRejectReason.duplicateTime);
    }
    final dt = dtMs / 1000.0;
    final d = haversineMeters(last.lat, last.lon, sample.lat, sample.lon);
    final speed = d / dt;

    // 자동 일시정지 중: 정지 지점에서 충분히 멀어지고 의미 있는 속도로 움직이면 자동 재개한다.
    var resumedFromAutoPause = false;
    if (_pauseMode == LivePauseMode.auto) {
      final previous = _lastSampleAt ?? last.time!;
      final resumeDtMs = timestamp.difference(previous).inMilliseconds;
      if (resumeDtMs <= 0) {
        rejectedDuplicates++;
        return const LivePointResult.rejected(LiveRejectReason.duplicateTime);
      }
      final resumeSpeed = d / (resumeDtMs / 1000.0);
      _lastSampleAt = timestamp;
      // GPS 지터(1~3m 흔들림)와 구분하기 위해 정지 지점에서 4m 이상 + 초속 0.8m 이상일 때만 재개.
      if (d < autoResumeMinDistanceMeters ||
          resumeSpeed < autoResumeSpeedThresholdMps) {
        return const LivePointResult.rejected(LiveRejectReason.paused);
      }
      _pauseMode = LivePauseMode.none;
      _autoPausedAt = null;
      _activeSince = timestamp;
      _lastMovementAt = timestamp;
      _movingStreak = 2;
      resumedFromAutoPause = true;
    }

    if (speed > maxSpeedMetersPerSecond) {
      rejectedSpikes++;
      return LivePointResult.rejected(
        LiveRejectReason.spike,
        distanceMeters: d,
        speedMps: speed,
      );
    }

    if (!resumedFromAutoPause) {
      _lastSampleAt = timestamp;
      final moving = _isMovingSample(sample.speed, speed);
      if (moving) {
        _movingStreak++;
        // 한 번의 GPS 지터로 멈춤 시계가 리셋되지 않도록 연속 두 측정값이 움직일 때만 갱신한다.
        if (_movingStreak >= 2) _lastMovementAt = timestamp;
      } else {
        _movingStreak = 0;
        if (_lastMovementAt != null &&
            timestamp.difference(_lastMovementAt!) >= autoPauseDelay) {
          // 멈춘 지점에서 3초가 지나면 그 시점으로 자동 일시정지한다. (정지 중 지터 값은 기록하지 않는다)
          _enterAutoPause(_lastMovementAt!.add(autoPauseDelay));
          return const LivePointResult.rejected(LiveRejectReason.paused);
        }
      }
    }

    // 진행 방위: 충분히 움직였으면 두 점 사이 방위, 아니면 기기 방향 또는 직전 방위.
    var bearing = _lastBearing;
    if (d >= _bearingMinMoveMeters) {
      bearing = initialBearingDegrees(last.lat, last.lon, sample.lat, sample.lon);
    } else {
      final heading = _validHeading(sample.heading);
      if (heading != null) bearing = heading;
    }
    _lastBearing = bearing;

    final i = _points.length;
    _points.add(
      RunPoint(
        lat: sample.lat,
        lon: sample.lon,
        ele: ele,
        time: timestamp,
        hr: sample.hr,
        cadence: sample.cadence,
      ),
    );
    final dist = totalDistance + d;
    _distances.add(dist);
    _elapsed.add(elapsedAt(timestamp));
    _bearings.add(bearing);

    // 최근 15초 구간 페이스 (RunData.build와 같은 방식).
    var w = _paceWindowStart;
    while (w < i - 1 && _elapsed[i] - _elapsed[w] > paceWindowSeconds) {
      w++;
    }
    _paceWindowStart = w;
    final windowDistance = _distances[i] - _distances[w];
    final windowSeconds = _elapsed[i] - _elapsed[w];
    double? pace;
    if (windowDistance >= 0.5 && windowSeconds > 0.5) {
      pace = (windowSeconds / (windowDistance / 1000.0))
          .clamp(_minPaceSecondsPerKm, _maxPaceSecondsPerKm)
          .toDouble();
    } else if (i > 1 && _paces[i - 1] != null) {
      pace = _paces[i - 1];
    }
    _paces.add(pace);

    // 1km 마커.
    while (dist >= _nextKm * 1000.0) {
      _kmMarkers.add(
        KmMarker(
          km: _nextKm,
          index: i,
          lat: sample.lat,
          lon: sample.lon,
        ),
      );
      _nextKm++;
    }

    return LivePointResult.accepted(distanceMeters: d, speedMps: speed);
  }

  /// 지금까지의 기록으로 [RunData]를 만든다. (리플레이 전환용)
  RunData buildRunData({String? title, String device = 'SparkRun'}) {
    return RunData(
      title: title ?? defaultTitle(),
      device: device,
      points: List<RunPoint>.unmodifiable(_points),
      distances: List<double>.unmodifiable(_distances),
      elapsed: List<double>.unmodifiable(_elapsed),
      bearings: List<double>.unmodifiable(_bearings),
      paces: List<double?>.unmodifiable(_paces),
      kmMarkers: List<KmMarker>.unmodifiable(_kmMarkers),
      startTime: _startTime,
    );
  }

  /// 기본 제목: `2026.12.25 실시간 러닝`
  String defaultTitle([DateTime? now]) {
    final t = _startTime ?? now ?? DateTime.now();
    return '${DateFormat('yyyy.MM.dd').format(t)} 실시간 러닝';
  }

  /// 저장 파일 이름: `run_yyyyMMdd_HHmm.gpx`
  static String fileNameFor(DateTime start) {
    return 'run_${DateFormat('yyyyMMdd_HHmm').format(start)}.gpx';
  }

  /// 앱 문서 폴더 기준 상대 경로: `runs/run_yyyyMMdd_HHmm.gpx`
  static String relativePathFor(DateTime start) {
    return 'runs/${fileNameFor(start)}';
  }

  /// 지금까지의 기록을 GPX 1.1 문자열로 만든다.
  String buildGpx({String? title, String device = 'SparkRun'}) {
    final name = title ?? defaultTitle();
    final creator = device.trim().isEmpty ? 'SparkRun' : device.trim();
    const gpxNs = 'http://www.topografix.com/GPX/1/1';
    const xsiNs = 'http://www.w3.org/2001/XMLSchema-instance';

    final builder = XmlBuilder();
    builder.processing('xml', 'version="1.0" encoding="UTF-8"');
    builder.element('gpx', nest: () {
      builder.attribute('version', '1.1');
      builder.attribute('creator', creator);
      builder.namespace(gpxNs);
      builder.namespace(xsiNs, 'xsi');
      builder.attribute(
        'schemaLocation',
        '$gpxNs $gpxNs/gpx.xsd',
        namespace: xsiNs,
      );
      builder.element('metadata', nest: () {
        builder.element('name', nest: name);
        if (_startTime != null) {
          builder.element('time', nest: _startTime!.toUtc().toIso8601String());
        }
      });
      builder.element('trk', nest: () {
        builder.element('name', nest: name);
        builder.element('type', nest: 'running');
        builder.element('trkseg', nest: () {
          for (final p in _points) {
            builder.element('trkpt', nest: () {
              builder.attribute('lat', p.lat.toStringAsFixed(7));
              builder.attribute('lon', p.lon.toStringAsFixed(7));
              builder.element('ele', nest: p.ele.toStringAsFixed(1));
              if (p.time != null) {
                builder.element(
                  'time',
                  nest: p.time!.toUtc().toIso8601String(),
                );
              }
            });
          }
        });
      });
    });
    return builder.buildDocument().toXmlString(pretty: true, indent: '  ');
  }

  static double? _validHeading(double? heading) {
    if (heading == null || !heading.isFinite) return null;
    if (heading < 0 || heading >= 360) return null;
    return heading;
  }

  /// 측정값이 '움직임'인지: 직전 승인 지점에서 계산한 이동 속도 또는 기기가 알려 준 속도가
  /// 임계값([autoPauseSpeedThresholdMps]) 이상이면 움직이는 것으로 본다.
  static bool _isMovingSample(double? deviceSpeed, double displacementSpeed) {
    if (displacementSpeed >= autoPauseSpeedThresholdMps) return true;
    if (deviceSpeed != null &&
        deviceSpeed.isFinite &&
        deviceSpeed >= autoPauseSpeedThresholdMps) {
      return true;
    }
    return false;
  }
}
