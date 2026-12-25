import 'package:flutter_test/flutter_test.dart';
import 'package:run3d/models/health_session.dart';
import 'package:run3d/models/run_data.dart';
import 'package:run3d/services/health_run_mapper.dart';

/// 2026-12-24 18:30(KST) 기준 밀리초.
final int _baseMs = DateTime(2026, 12, 24, 18, 30).millisecondsSinceEpoch;

HealthSession _session({
  String id = 'session-1',
  int exerciseType = 56,
  String title = '저녁 러닝',
  double distanceMeters = 5050,
  String sourcePackage = 'com.sec.android.app.shealth',
  String sourceApp = 'Samsung Health',
}) {
  return HealthSession(
    id: id,
    exerciseType: exerciseType,
    title: title,
    startTime: DateTime.fromMillisecondsSinceEpoch(_baseMs),
    endTime: DateTime.fromMillisecondsSinceEpoch(_baseMs + 32 * 60 * 1000),
    distanceMeters: distanceMeters,
    sourcePackage: sourcePackage,
    sourceApp: sourceApp,
  );
}

/// 1초 간격, 약 3 m/s(북쪽)로 60개 지점.
List<HealthRoutePoint> _route({
  int count = 60,
  int intervalMs = 1000,
  double latStep = 0.00002695,
  double startLat = 36.0500,
  double startLon = 129.3600,
}) {
  return [
    for (var i = 0; i < count; i++)
      HealthRoutePoint(
        lat: startLat + latStep * i,
        lon: startLon,
        ele: 10.0 + i * 0.5,
        timeMs: _baseMs + i * intervalMs,
      ),
  ];
}

void main() {
  group('HealthRunMapper', () {
    test('경로·심박·속도 시계열을 RunData로 변환한다', () {
      final data = HealthRunMapper.map(
        session: _session(),
        route: _route(),
        heartRates: [
          for (var i = 0; i < 60; i += 5)
            HealthHeartRateSample(timeMs: _baseMs + i * 1000, bpm: 140 + i),
        ],
        speeds: [
          for (var i = 0; i < 60; i += 5)
            HealthSpeedSample(timeMs: _baseMs + i * 1000, metersPerSecond: 4.0),
        ],
      );

      expect(data.title, '2026.12.24 저녁 러닝');
      expect(data.device, 'Samsung Health');
      expect(data.length, 60);
      expect(data.points.first.lat, closeTo(36.0500, 1e-9));
      expect(data.points.first.ele, 10.0);
      expect(data.points.last.ele, closeTo(10.0 + 59 * 0.5, 1e-9));
      expect(data.points.first.time, DateTime.fromMillisecondsSinceEpoch(_baseMs));
      expect(data.totalElapsed, closeTo(59, 0.01));
      expect(data.totalDistance, closeTo(59 * 3.0, 3));

      // 심박: 시각이 가장 가까운 표본(±30초 이내).
      expect(data.points[0].hr, 140);
      expect(data.points[5].hr, 145);
      expect(data.points[59].hr, 195);

      // 페이스: SpeedRecord 4.0 m/s → 250초/km 로 보정된다.
      expect(data.paces[0], closeTo(250, 0.01));
      expect(data.paces[30], closeTo(250, 0.01));
      expect(data.paces[59], closeTo(250, 0.01));

      // 1km 마커는 이 짧은 경로에는 없다.
      expect(data.kmMarkers, isEmpty);
      expect(data.minEle, closeTo(10.0, 1e-9));
      expect(data.maxEle, closeTo(10.0 + 59 * 0.5, 1e-9));
    });

    test('제목이 없으면 운동 종류로 제목을 만들고, 이미 날짜가 있으면 그대로 둔다', () {
      final untitled = _session(title: '');
      expect(HealthRunMapper.buildTitle(untitled), '2026.12.24 러닝');

      final alreadyDated = _session(title: '2026.12.24 새벽 러닝');
      expect(HealthRunMapper.buildTitle(alreadyDated), '2026.12.24 새벽 러닝');
    });

    test('GPS 경로가 2개 지점 미만이면 친절한 한국어 예외를 던진다', () {
      expect(
        () => HealthRunMapper.map(session: _session(), route: const []),
        throwsA(
          isA<HealthRunException>().having(
            (e) => e.message,
            'message',
            contains('GPS 경로가 없어요'),
          ),
        ),
      );
      expect(
        () => HealthRunMapper.map(session: _session(), route: [_route().first]),
        throwsA(isA<HealthRunException>()),
      );
    });

    test('잘못된 좌표·중복 시각은 걸러지고 시각순으로 정렬된다', () {
      final points = [
        HealthRoutePoint(lat: 36.05002, lon: 129.36, ele: 12, timeMs: _baseMs + 2000),
        HealthRoutePoint(lat: 36.05000, lon: 129.36, ele: 10, timeMs: _baseMs),
        HealthRoutePoint(lat: 36.05000, lon: 129.36, ele: 11, timeMs: _baseMs), // 중복 시각
        HealthRoutePoint(lat: 999, lon: 129.36, ele: 0, timeMs: _baseMs + 3000), // 범위 밖
        HealthRoutePoint(lat: 36.05001, lon: 129.36, ele: 11, timeMs: _baseMs + 1000),
      ];
      final data = HealthRunMapper.map(session: _session(), route: points);
      expect(data.length, 3);
      expect(data.points[0].ele, 10);
      expect(data.points[1].ele, 11);
      expect(data.points[2].ele, 12);
    });

    test('멀리 떨어진 심박·속도 표본은 적용하지 않는다', () {
      final data = HealthRunMapper.map(
        session: _session(),
        route: _route(count: 20, intervalMs: 1000),
        heartRates: [
          // 마지막 지점(19초)에서 60초 떨어진 표본 → ±30초 밖이라 무시.
          HealthHeartRateSample(timeMs: _baseMs + 80 * 1000, bpm: 155),
        ],
        speeds: [
          // 모든 지점에서 15초 밖 → GPS 거리 기반 페이스를 그대로 쓴다.
          HealthSpeedSample(timeMs: _baseMs + 60 * 1000, metersPerSecond: 5.0),
        ],
      );
      expect(data.points.every((p) => p.hr == null), isTrue);
      final gpsPace = data.paces[10];
      expect(gpsPace, isNotNull);
      expect(gpsPace!, isNot(closeTo(200, 0.5))); // 5 m/s(200 s/km)로 덮이지 않았다
    });

    test('속도가 0 이하인 표본은 무시한다', () {
      final data = HealthRunMapper.map(
        session: _session(),
        route: _route(count: 10),
        speeds: [
          for (var i = 0; i < 10; i++)
            HealthSpeedSample(timeMs: _baseMs + i * 1000, metersPerSecond: 0),
        ],
      );
      // 속도 표본이 전부 무효라 GPS 기반 페이스(약 333 s/km)가 유지된다.
      expect(data.paces[5], isNotNull);
      expect(data.paces[5]!, closeTo(333, 15));
    });
  });

  group('HealthSession', () {
    test('맵에서 세션을 만들고 표시용 라벨을 계산한다', () {
      final session = HealthSession.fromMap({
        'id': 'abc',
        'exerciseType': 56,
        'title': '아침 러닝',
        'startTime': _baseMs,
        'endTime': _baseMs + (32 * 60 + 10) * 1000,
        'distanceMeters': 5060.0,
        'sourcePackage': 'com.sec.android.app.shealth',
        'sourceApp': '',
      });

      expect(session.id, 'abc');
      expect(session.exerciseLabel, '러닝');
      expect(session.sourceApp, 'Samsung Health'); // 알려진 패키지 이름으로 대체
      expect(session.dateLabel, '2026.12.24 (목) 18:30');
      expect(session.durationLabel, '32분 10초');
      expect(session.distanceLabel, '5.06 km');
      expect(session.hasDistance, isTrue);
    });

    test('거리 정보가 없으면 안내 문구를 쓴다', () {
      final session = _session(distanceMeters: 0, title: '');
      expect(session.distanceLabel, '거리 정보 없음');
      expect(session.hasDistance, isFalse);
      expect(session.exerciseLabel, '러닝');
    });

    test('운동 종류 코드를 한국어로 매핑한다', () {
      expect(HealthExerciseType.label(56), '러닝');
      expect(HealthExerciseType.label(57), '트레드밀 러닝');
      expect(HealthExerciseType.label(79), '걷기');
      expect(HealthExerciseType.label(37), '하이킹');
      expect(HealthExerciseType.label(8), '자전거');
      expect(HealthExerciseType.label(9999), '운동');
      expect(HealthExerciseType.isRunLike(56), isTrue);
      expect(HealthExerciseType.isRunLike(74), isFalse);
    });

    test('기간 표시 포맷', () {
      expect(HealthSession.formatDuration(const Duration(seconds: 45)), '45초');
      expect(HealthSession.formatDuration(const Duration(minutes: 32, seconds: 10)), '32분 10초');
      expect(HealthSession.formatDuration(const Duration(hours: 1, minutes: 5, seconds: 7)), '1시간 5분');
    });
  });

  group('HealthSessionDetail', () {
    final session = _session();

    test('ok 상태의 경로·심박·속도를 파싱한다', () {
      final detail = HealthSessionDetail.fromMap({
        'status': 'ok',
        'session': {
          'id': 'session-1',
          'exerciseType': 56,
          'title': '저녁 러닝',
          'startTime': _baseMs,
          'endTime': _baseMs + 60000,
          'distanceMeters': 500.0,
          'sourcePackage': 'com.nike.plusgps',
          'sourceApp': 'Nike Run Club',
        },
        'route': [
          {'lat': 36.05, 'lon': 129.36, 'alt': 10.0, 'time': _baseMs},
          {'lat': 36.0501, 'lon': 129.36, 'alt': 12.5, 'time': _baseMs + 1000},
        ],
        'heartRates': [
          {'time': _baseMs, 'bpm': 150},
        ],
        'speeds': [
          {'time': _baseMs, 'metersPerSecond': 3.5},
        ],
      }, fallbackSession: session);

      expect(detail.status, HealthSessionDetailStatus.ok);
      expect(detail.session.sourceApp, 'Nike Run Club');
      expect(detail.route.length, 2);
      expect(detail.route[1].ele, 12.5);
      expect(detail.heartRates.single.bpm, 150);
      expect(detail.speeds.single.metersPerSecond, 3.5);

      final data = HealthRunMapper.map(
        session: detail.session,
        route: detail.route,
        heartRates: detail.heartRates,
        speeds: detail.speeds,
      );
      expect(data.length, 2);
      expect(data.points[0].hr, 150);
    });

    test('consent_required · no_route 상태를 구분한다', () {
      final consent = HealthSessionDetail.fromMap({
        'status': 'consent_required',
      }, fallbackSession: session);
      expect(consent.status, HealthSessionDetailStatus.consentRequired);
      expect(consent.session.id, 'session-1');
      expect(consent.route, isEmpty);

      final noRoute = HealthSessionDetail.fromMap({
        'status': 'no_route',
        'session': {
          'id': 'treadmill',
          'exerciseType': 57,
          'title': '',
          'startTime': _baseMs,
          'endTime': _baseMs + 1800000,
          'distanceMeters': 5000.0,
          'sourcePackage': 'com.sec.android.app.shealth',
          'sourceApp': 'Samsung Health',
        },
        'route': [],
        'heartRates': [],
        'speeds': [],
      });
      expect(noRoute.status, HealthSessionDetailStatus.noRoute);
      expect(noRoute.session.exerciseLabel, '트레드밀 러닝');
      expect(noRoute.session.distanceLabel, '5.00 km');
      expect(
        () => HealthRunMapper.map(session: noRoute.session, route: noRoute.route),
        throwsA(isA<HealthRunException>()),
      );
    });
  });

  group('RunData 와의 호환', () {
    test('변환된 RunData로 재생 위치를 계산할 수 있다', () {
      final data = HealthRunMapper.map(
        session: _session(),
        route: _route(count: 30),
        heartRates: const [],
        speeds: const [],
      );
      expect(data.indexAtElapsed(0), 0);
      expect(data.indexAtElapsed(10.4), 10);
      expect(data.indexAtElapsed(999), 29);
      expect(RunData.formatPace(data.paces[10]), isNot('0:00'));
    });
  });
}
