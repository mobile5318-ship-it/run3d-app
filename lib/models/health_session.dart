/// Health Connect 운동 종류 코드(`ExerciseSessionRecord.exerciseType`) → 한국어 이름.
class HealthExerciseType {
  HealthExerciseType._();

  static const Map<int, String> labels = {
    0: '기타 운동',
    2: '배드민턴',
    4: '야구',
    5: '농구',
    8: '자전거',
    9: '실내 자전거',
    10: '부트캠프',
    11: '복싱',
    13: '맨몸운동',
    14: '크리켓',
    16: '댄스',
    25: '일립티컬',
    26: '그룹 운동',
    27: '펜싱',
    28: '미식축구',
    29: '호주식 축구',
    31: '프리스비',
    32: '골프',
    33: '호흡 운동',
    34: '체조',
    35: '핸드볼',
    36: 'HIIT',
    37: '하이킹',
    38: '아이스하키',
    39: '아이스 스케이팅',
    44: '무술',
    46: '패들링',
    47: '패러글라이딩',
    48: '필라테스',
    50: '라켓볼',
    51: '암벽등반',
    52: '롤러하키',
    53: '조정',
    54: '로잉머신',
    55: '럭비',
    56: '러닝',
    57: '트레드밀 러닝',
    58: '세일링',
    59: '스쿠버다이빙',
    60: '스케이팅',
    61: '스키',
    62: '스노보드',
    63: '스노슈잉',
    64: '축구',
    65: '소프트볼',
    66: '스쿼시',
    68: '계단 오르기',
    69: '스텝밀',
    70: '근력운동',
    71: '스트레칭',
    72: '서핑',
    73: '오픈워터 수영',
    74: '수영',
    75: '탁구',
    76: '테니스',
    78: '배구',
    79: '걷기',
    80: '수구',
    81: '웨이트 트레이닝',
    82: '휠체어',
    83: '요가',
  };

  static String label(int type) => labels[type] ?? '운동';

  /// GPS 경로 기반 3D 재생에 주로 쓰는 러닝·걷기·하이킹 계열인지.
  static bool isRunLike(int type) => const {37, 56, 57, 79}.contains(type);
}

/// 출처 앱 패키지 이름 → 표시 이름 (네이티브에서 앱 이름을 못 가져올 때의 대체값).
const Map<String, String> kKnownHealthSourceApps = {
  'com.sec.android.app.shealth': 'Samsung Health',
  'com.nike.plusgps': 'Nike Run Club',
  'com.strava': 'Strava',
  'com.garmin.android.apps.connectmobile': 'Garmin Connect',
  'com.google.android.apps.fitness': 'Google Fit',
  'com.runtastic.android': 'adidas Running',
  'fi.polar.polarflow': 'Polar Flow',
  'com.huami.watch.hmwatchmanager': 'Zepp',
  'com.google.android.apps.healthdata': 'Health Connect',
};

/// Health Connect에서 읽은 운동 세션 한 개.
class HealthSession {
  final String id;
  final int exerciseType;
  final String title;
  final DateTime startTime;
  final DateTime endTime;
  final double distanceMeters;
  final String sourcePackage;
  final String sourceApp;

  const HealthSession({
    required this.id,
    required this.exerciseType,
    required this.title,
    required this.startTime,
    required this.endTime,
    required this.distanceMeters,
    required this.sourcePackage,
    required this.sourceApp,
  });

  factory HealthSession.fromMap(Map<dynamic, dynamic> map) {
    final startMs = _toInt(map['startTime']);
    final endMs = _toInt(map['endTime']);
    final packageName = (map['sourcePackage'] ?? '').toString();
    final appLabel = (map['sourceApp'] ?? '').toString().trim();
    return HealthSession(
      id: (map['id'] ?? '').toString(),
      exerciseType: _toInt(map['exerciseType']),
      title: (map['title'] ?? '').toString().trim(),
      startTime: DateTime.fromMillisecondsSinceEpoch(startMs),
      endTime: DateTime.fromMillisecondsSinceEpoch(endMs),
      distanceMeters: _toDouble(map['distanceMeters']),
      sourcePackage: packageName,
      sourceApp: appLabel.isNotEmpty && appLabel != packageName
          ? appLabel
          : kKnownHealthSourceApps[packageName] ??
              (packageName.isNotEmpty ? packageName : '헬스 커넥트'),
    );
  }

  String get exerciseLabel => HealthExerciseType.label(exerciseType);

  Duration get duration {
    final d = endTime.difference(startTime);
    return d.isNegative ? Duration.zero : d;
  }

  bool get hasDistance => distanceMeters > 0.5;

  /// 예: `2026.12.24 (목) 18:32`
  String get dateLabel {
    const weekdays = ['월', '화', '수', '목', '금', '토', '일'];
    final w = weekdays[startTime.weekday - 1];
    String two(int v) => v.toString().padLeft(2, '0');
    return '${startTime.year}.${two(startTime.month)}.${two(startTime.day)} '
        '($w) ${two(startTime.hour)}:${two(startTime.minute)}';
  }

  /// 예: `32분 10초`, `1시간 5분`, `45초`
  String get durationLabel => formatDuration(duration);

  /// 예: `5.06 km`, 거리 정보가 없으면 `거리 정보 없음`
  String get distanceLabel =>
      hasDistance ? '${(distanceMeters / 1000.0).toStringAsFixed(2)} km' : '거리 정보 없음';

  static String formatDuration(Duration duration) {
    final total = duration.isNegative ? 0 : duration.inSeconds;
    final h = total ~/ 3600;
    final m = (total % 3600) ~/ 60;
    final s = total % 60;
    if (h > 0) return '$h시간 $m분';
    if (m > 0) return '$m분 $s초';
    return '$s초';
  }
}

/// Health Connect GPS 경로의 한 지점.
class HealthRoutePoint {
  final double lat;
  final double lon;
  final double ele;
  final int timeMs;

  const HealthRoutePoint({
    required this.lat,
    required this.lon,
    this.ele = 0,
    required this.timeMs,
  });

  factory HealthRoutePoint.fromMap(Map<dynamic, dynamic> map) {
    return HealthRoutePoint(
      lat: _toDouble(map['lat']),
      lon: _toDouble(map['lon']),
      ele: _toDouble(map['alt']),
      timeMs: _toInt(map['time']),
    );
  }
}

/// 심박 표본 하나 (시각, bpm).
class HealthHeartRateSample {
  final int timeMs;
  final int bpm;

  const HealthHeartRateSample({required this.timeMs, required this.bpm});

  factory HealthHeartRateSample.fromMap(Map<dynamic, dynamic> map) {
    return HealthHeartRateSample(
      timeMs: _toInt(map['time']),
      bpm: _toInt(map['bpm']),
    );
  }
}

/// 속도 표본 하나 (시각, m/s).
class HealthSpeedSample {
  final int timeMs;
  final double metersPerSecond;

  const HealthSpeedSample({required this.timeMs, required this.metersPerSecond});

  factory HealthSpeedSample.fromMap(Map<dynamic, dynamic> map) {
    return HealthSpeedSample(
      timeMs: _toInt(map['time']),
      metersPerSecond: _toDouble(map['metersPerSecond']),
    );
  }
}

enum HealthSessionDetailStatus { ok, consentRequired, noRoute }

/// 운동 세션 상세 조회 결과.
class HealthSessionDetail {
  final HealthSessionDetailStatus status;
  final HealthSession session;
  final List<HealthRoutePoint> route;
  final List<HealthHeartRateSample> heartRates;
  final List<HealthSpeedSample> speeds;

  const HealthSessionDetail({
    required this.status,
    required this.session,
    this.route = const [],
    this.heartRates = const [],
    this.speeds = const [],
  });

  factory HealthSessionDetail.fromMap(
    Map<dynamic, dynamic> map, {
    HealthSession? fallbackSession,
  }) {
    final statusText = (map['status'] ?? '').toString();
    final status = switch (statusText) {
      'ok' => HealthSessionDetailStatus.ok,
      'consent_required' => HealthSessionDetailStatus.consentRequired,
      _ => HealthSessionDetailStatus.noRoute,
    };

    final rawSession = map['session'];
    final session = rawSession is Map
        ? HealthSession.fromMap(rawSession)
        : fallbackSession;
    if (session == null) {
      throw const FormatException('운동 세션 정보가 없습니다.');
    }

    List<T> parseList<T>(Object? raw, T Function(Map<dynamic, dynamic>) fromMap) {
      if (raw is! List) return <T>[];
      return raw.whereType<Map>().map(fromMap).toList();
    }

    return HealthSessionDetail(
      status: status,
      session: session,
      route: parseList(map['route'], HealthRoutePoint.fromMap),
      heartRates: parseList(map['heartRates'], HealthHeartRateSample.fromMap),
      speeds: parseList(map['speeds'], HealthSpeedSample.fromMap),
    );
  }
}

int _toInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.round();
  if (value is String) {
    return int.tryParse(value) ?? (double.tryParse(value)?.round() ?? 0);
  }
  return 0;
}

double _toDouble(Object? value) {
  if (value is double) return value;
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? 0;
  return 0;
}
