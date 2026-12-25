import 'package:flutter_test/flutter_test.dart';
import 'package:run3d/services/gpx_parser.dart';
import 'package:run3d/services/live_run_tracker.dart';

/// 위도 1도에 해당하는 거리(m). (Run3D haversine의 지구 반지름 6371000m 기준)
const double _metersPerDegreeLat = 6371000.0 * 3.141592653589793 / 180.0;

double _latAt(double metersNorth) => 36.0500 + metersNorth / _metersPerDegreeLat;

const double _baseLon = 129.3600;

LiveSample _sample({
  required DateTime time,
  required double metersNorth,
  double accuracy = 5.0,
  double ele = 12.0,
  double? heading,
}) {
  return LiveSample(
    lat: _latAt(metersNorth),
    lon: _baseLon,
    ele: ele,
    accuracy: accuracy,
    time: time,
    heading: heading,
  );
}

void main() {
  final t0 = DateTime(2026, 12, 25, 6, 30, 0);

  group('GPS 필터링', () {
    test('정확도가 25m를 넘는 측정값은 버린다', () {
      final tracker = LiveRunTracker()..start(t0);
      final first = tracker.addPosition(
        _sample(time: t0, metersNorth: 0, accuracy: 5),
      );
      expect(first.accepted, isTrue);

      final bad = tracker.addPosition(
        _sample(time: t0.add(const Duration(seconds: 1)), metersNorth: 3, accuracy: 25.1),
      );
      expect(bad.accepted, isFalse);
      expect(bad.reason, LiveRejectReason.poorAccuracy);
      expect(tracker.length, 1);
      expect(tracker.rejectedPoorAccuracy, 1);

      // 경계값 25.0m는 허용한다.
      final ok = tracker.addPosition(
        _sample(time: t0.add(const Duration(seconds: 2)), metersNorth: 6, accuracy: 25.0),
      );
      expect(ok.accepted, isTrue);
      expect(tracker.length, 2);
    });

    test('초속 12m를 넘는 비정상 점프(스파이크)는 버린다', () {
      final tracker = LiveRunTracker()..start(t0);
      tracker.addPosition(_sample(time: t0, metersNorth: 0));

      // 1초에 30m → 30 m/s, 스파이크.
      final spike = tracker.addPosition(
        _sample(time: t0.add(const Duration(seconds: 1)), metersNorth: 30),
      );
      expect(spike.accepted, isFalse);
      expect(spike.reason, LiveRejectReason.spike);
      expect(spike.speedMps, greaterThan(12));
      expect(tracker.length, 1);
      expect(tracker.rejectedSpikes, 1);

      // 스파이크 다음의 정상 지점은 마지막 승인 지점 기준으로 계산한다.
      final normal = tracker.addPosition(
        _sample(time: t0.add(const Duration(seconds: 2)), metersNorth: 6),
      );
      expect(normal.accepted, isTrue);
      expect(tracker.length, 2);
      expect(tracker.totalDistance, closeTo(6.0, 0.05));
    });

    test('초속 12m 경계 이하는 허용한다', () {
      final tracker = LiveRunTracker()..start(t0);
      tracker.addPosition(_sample(time: t0, metersNorth: 0));
      // 1초에 11m → 11 m/s.
      final ok = tracker.addPosition(
        _sample(time: t0.add(const Duration(seconds: 1)), metersNorth: 11),
      );
      expect(ok.accepted, isTrue);
      expect(ok.speedMps, closeTo(11.0, 0.05));
    });

    test('시각이 같거나 이전인 측정값과 잘못된 좌표는 버린다', () {
      final tracker = LiveRunTracker()..start(t0);
      tracker.addPosition(_sample(time: t0, metersNorth: 0));

      final sameTime = tracker.addPosition(_sample(time: t0, metersNorth: 3));
      expect(sameTime.accepted, isFalse);
      expect(sameTime.reason, LiveRejectReason.duplicateTime);

      final invalid = tracker.addPosition(
        LiveSample(lat: 95, lon: _baseLon, time: t0.add(const Duration(seconds: 1))),
      );
      expect(invalid.accepted, isFalse);
      expect(invalid.reason, LiveRejectReason.invalidCoordinate);

      expect(tracker.length, 1);
      expect(tracker.rejectedDuplicates, 1);
    });

    test('일시정지 중에 들어온 측정값은 버린다', () {
      final tracker = LiveRunTracker()..start(t0);
      tracker.addPosition(_sample(time: t0, metersNorth: 0));
      tracker.pause(t0.add(const Duration(seconds: 1)));

      final paused = tracker.addPosition(
        _sample(time: t0.add(const Duration(seconds: 2)), metersNorth: 6),
      );
      expect(paused.accepted, isFalse);
      expect(paused.reason, LiveRejectReason.paused);
      expect(tracker.length, 1);
    });
  });

  group('거리 · 페이스 · 마커', () {
    test('최근 15초 구간으로 페이스를 계산한다', () {
      final tracker = LiveRunTracker()..start(t0);
      // 1초마다 3m 북쪽 이동 = 3 m/s = 333.3 초/km (5:33/km)
      for (var i = 0; i < 25; i++) {
        final result = tracker.addPosition(
          _sample(time: t0.add(Duration(seconds: i)), metersNorth: i * 3.0),
        );
        expect(result.accepted, isTrue);
      }

      expect(tracker.length, 25);
      expect(tracker.totalDistance, closeTo(72.0, 0.2));
      // i=0은 페이스 없음, 이후 333.3 초/km 부근.
      expect(tracker.paces.first, isNull);
      expect(tracker.paces[10], closeTo(333.33, 1.0));
      expect(tracker.currentPace, closeTo(333.33, 1.0));
    });

    test('속도가 바뀌면 최근 15초 구간 페이스가 따라 바뀐다', () {
      final tracker = LiveRunTracker()..start(t0);
      // 0~19초: 3 m/s, 20~39초: 6 m/s
      var meters = 0.0;
      for (var i = 0; i < 40; i++) {
        if (i > 0) meters += i < 20 ? 3.0 : 6.0;
        final result = tracker.addPosition(
          _sample(time: t0.add(Duration(seconds: i)), metersNorth: meters),
        );
        expect(result.accepted, isTrue);
      }
      // 최근 15초(6 m/s) 구간: 15초에 90m → 166.7 초/km 부근.
      expect(tracker.currentPace, closeTo(1000.0 / 6.0, 1.5));
    });

    test('1km를 넘으면 km 마커를 추가한다', () {
      final tracker = LiveRunTracker()..start(t0);
      // 1초마다 5m 북쪽 이동 = 5 m/s. 210초 → 1050m.
      for (var i = 0; i <= 210; i++) {
        final result = tracker.addPosition(
          _sample(time: t0.add(Duration(seconds: i)), metersNorth: i * 5.0),
        );
        expect(result.accepted, isTrue);
      }

      expect(tracker.totalDistance, closeTo(1050.0, 1.0));
      expect(tracker.kmMarkers.length, 1);
      final marker = tracker.kmMarkers.first;
      expect(marker.km, 1);
      expect(tracker.distances[marker.index], greaterThanOrEqualTo(1000.0));
      expect(tracker.distances[marker.index - 1], lessThan(1000.0));
      expect(marker.lat, closeTo(_latAt(1000.0), 0.00002));
    });

    test('북쪽으로 달리면 진행 방위가 0도에 가깝다', () {
      final tracker = LiveRunTracker()..start(t0);
      tracker.addPosition(_sample(time: t0, metersNorth: 0));
      tracker.addPosition(_sample(time: t0.add(const Duration(seconds: 1)), metersNorth: 5));
      // 0 또는 360 부근.
      final bearing = tracker.currentBearing;
      expect(bearing < 1.0 || bearing > 359.0, isTrue);
    });
  });

  group('일시정지 · 경과 시간', () {
    test('일시정지한 시간은 경과 시간에서 제외한다', () {
      final tracker = LiveRunTracker()..start(t0);
      tracker.addPosition(_sample(time: t0, metersNorth: 0));
      tracker.addPosition(_sample(time: t0.add(const Duration(seconds: 1)), metersNorth: 3));
      tracker.addPosition(_sample(time: t0.add(const Duration(seconds: 2)), metersNorth: 6));

      final pauseAt = t0.add(const Duration(seconds: 3));
      tracker.pause(pauseAt);
      expect(tracker.isPaused, isTrue);
      expect(tracker.elapsedAt(pauseAt), closeTo(3.0, 0.001));
      // 1분 동안 멈춰 있어도 경과 시간은 그대로.
      expect(tracker.elapsedAt(t0.add(const Duration(seconds: 63))), closeTo(3.0, 0.001));

      final resumeAt = t0.add(const Duration(seconds: 63));
      tracker.resume(resumeAt);
      expect(tracker.isPaused, isFalse);

      final resumed = tracker.addPosition(
        _sample(time: t0.add(const Duration(seconds: 64)), metersNorth: 9),
      );
      expect(resumed.accepted, isTrue);
      expect(tracker.elapsed.last, closeTo(4.0, 0.001));
      expect(tracker.elapsedAt(t0.add(const Duration(seconds: 65))), closeTo(5.0, 0.001));
    });
  });

  group('RunData · GPX', () {
    test('buildRunData는 기록과 같은 거리·시간·마커를 담는다', () {
      final tracker = LiveRunTracker()..start(t0);
      for (var i = 0; i < 5; i++) {
        tracker.addPosition(
          _sample(time: t0.add(Duration(seconds: i)), metersNorth: i * 3.0, ele: 10.0 + i),
        );
      }
      final data = tracker.buildRunData(title: '2026.12.25 실시간 러닝');
      expect(data.length, 5);
      expect(data.totalDistance, closeTo(12.0, 0.05));
      expect(data.totalElapsed, closeTo(4.0, 0.001));
      expect(data.device, 'Run3D');
      expect(data.title, '2026.12.25 실시간 러닝');
      expect(data.points.last.ele, 14.0);
      expect(data.startTime, t0);
    });

    test('GPX 1.1 문자열을 만들고 GpxParser로 다시 읽을 수 있다', () {
      final tracker = LiveRunTracker()..start(t0);
      for (var i = 0; i < 4; i++) {
        tracker.addPosition(
          _sample(
            time: t0.add(Duration(seconds: i * 2)),
            metersNorth: i * 6.0,
            ele: 20.0 + i,
          ),
        );
      }

      final gpx = tracker.buildGpx();
      expect(gpx, contains('version="1.1"'));
      expect(gpx, contains('xmlns="http://www.topografix.com/GPX/1/1"'));
      expect(gpx, contains('creator="Run3D"'));
      expect(gpx, contains('<trkpt lat="'));
      expect(gpx, contains('<ele>20.0</ele>'));
      expect(gpx, contains('>2026.12.25 실시간 러닝<'));

      final parsed = GpxParser.parse(gpx, fileName: 'run_20261225_0630.gpx');
      expect(parsed.length, 4);
      expect(parsed.title, '2026.12.25 실시간 러닝');
      expect(parsed.device, 'Run3D');
      expect(parsed.totalDistance, closeTo(tracker.totalDistance, 0.05));
      expect(parsed.totalElapsed, closeTo(6.0, 0.001));
      expect(parsed.points.first.lat, closeTo(_latAt(0), 1e-6));
      expect(parsed.points.last.ele, 23.0);
      expect(parsed.startTime, t0);
    });

    test('GPX 파일 이름은 run_yyyyMMdd_HHmm.gpx 형식이다', () {
      final start = DateTime(2026, 12, 25, 6, 5);
      expect(LiveRunTracker.fileNameFor(start), 'run_20261225_0605.gpx');
      expect(LiveRunTracker.relativePathFor(start), 'runs/run_20261225_0605.gpx');
    });

    test('기본 제목과 파일 이름을 시작 시각으로 만든다', () {
      final tracker = LiveRunTracker()..start(DateTime(2026, 12, 25, 18, 42));
      expect(tracker.defaultTitle(), '2026.12.25 실시간 러닝');
      expect(LiveRunTracker.fileNameFor(tracker.startTime!), 'run_20261225_1842.gpx');
    });
  });
}
