import 'package:flutter_test/flutter_test.dart';
import 'package:run3d/services/gpx_parser.dart';
import 'package:run3d/services/live_run_tracker.dart';

/// 위도 1도에 해당하는 거리(m). (SparkRun haversine의 지구 반지름 6371000m 기준)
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

  group('자동 일시정지 · 자동 재개 (v1.5.0)', () {
    DateTime at(int seconds) => t0.add(Duration(seconds: seconds));

    test('3초 이상 멈춰 있으면 자동 일시정지하고 경과 시간이 거기서 멈춘다', () {
      final tracker = LiveRunTracker()..start(t0);
      tracker.addPosition(_sample(time: at(0), metersNorth: 0));
      tracker.addPosition(_sample(time: at(1), metersNorth: 3));
      tracker.addPosition(_sample(time: at(2), metersNorth: 6));

      // 마지막 움직임(2초)에서 3초가 되기 전에는 일시정지하지 않는다.
      expect(tracker.checkAutoPause(at(4)), isFalse);
      expect(tracker.isPaused, isFalse);
      expect(tracker.pauseMode, LivePauseMode.none);

      // 2초 + 3초 = 5초 시점에 자동 일시정지.
      expect(tracker.checkAutoPause(at(5)), isTrue);
      expect(tracker.isPaused, isTrue);
      expect(tracker.isAutoPaused, isTrue);
      expect(tracker.isManualPaused, isFalse);
      expect(tracker.pauseMode, LivePauseMode.auto);
      expect(tracker.autoPausedAt, at(5));

      // 자동 일시정지 중에는 경과 시간이 멈춘다.
      expect(tracker.elapsedAt(at(5)), closeTo(5.0, 0.001));
      expect(tracker.elapsedAt(at(60)), closeTo(5.0, 0.001));

      // 아직 정지 중인 측정값은 기록되지 않는다.
      final still = tracker.addPosition(
        _sample(time: at(6), metersNorth: 6.5),
      );
      expect(still.accepted, isFalse);
      expect(still.reason, LiveRejectReason.paused);
      expect(tracker.length, 3);
      expect(tracker.elapsedAt(at(60)), closeTo(5.0, 0.001));
    });

    test('다시 움직이면 자동으로 재개하고, GPS 지터에는 재개하지 않는다', () {
      final tracker = LiveRunTracker()..start(t0);
      tracker.addPosition(_sample(time: at(0), metersNorth: 0));
      tracker.addPosition(_sample(time: at(1), metersNorth: 3));
      tracker.addPosition(_sample(time: at(2), metersNorth: 6));
      expect(tracker.checkAutoPause(at(5)), isTrue);

      // 1m 흔들림은 지터로 보고 그대로 자동 일시정지 상태를 유지한다.
      final jitter1 = tracker.addPosition(
        _sample(time: at(10), metersNorth: 7),
      );
      expect(jitter1.accepted, isFalse);
      expect(jitter1.reason, LiveRejectReason.paused);
      expect(tracker.isAutoPaused, isTrue);

      final jitter2 = tracker.addPosition(
        _sample(time: at(11), metersNorth: 7.5),
      );
      expect(jitter2.accepted, isFalse);
      expect(tracker.isAutoPaused, isTrue);

      // 정지 지점(6m)에서 6m 떨어져 1초 만에 움직임 → 자동 재개 + 이 지점 기록.
      final moved = tracker.addPosition(
        _sample(time: at(12), metersNorth: 12),
      );
      expect(moved.accepted, isTrue);
      expect(tracker.isPaused, isFalse);
      expect(tracker.pauseMode, LivePauseMode.none);
      expect(tracker.length, 4);
      expect(tracker.totalDistance, closeTo(12.0, 0.05));

      // 정지했던 시간(5초~12초)은 경과 시간에 들어가지 않는다.
      expect(tracker.elapsedAt(at(12)), closeTo(5.0, 0.001));
      expect(tracker.elapsedAt(at(13)), closeTo(6.0, 0.001));
    });

    test('사용자가 직접 누른 일시정지(manual)는 다시 움직여도 자동으로 재개하지 않는다', () {
      final tracker = LiveRunTracker()..start(t0);
      tracker.addPosition(_sample(time: at(0), metersNorth: 0));
      tracker.addPosition(_sample(time: at(1), metersNorth: 3));
      tracker.addPosition(_sample(time: at(2), metersNorth: 6));
      tracker.pause(at(3));

      expect(tracker.isPaused, isTrue);
      expect(tracker.isManualPaused, isTrue);
      expect(tracker.isAutoPaused, isFalse);
      expect(tracker.pauseMode, LivePauseMode.manual);

      // 시간이 아무리 지나도 자동 일시정지 판정은 일어나지 않는다.
      expect(tracker.checkAutoPause(at(600)), isFalse);
      expect(tracker.isManualPaused, isTrue);

      // 크게 움직이는 측정값이 들어와도 수동 일시정지 중에는 버리고 재개하지 않는다.
      final moving = tracker.addPosition(
        _sample(time: at(601), metersNorth: 60),
      );
      expect(moving.accepted, isFalse);
      expect(moving.reason, LiveRejectReason.paused);
      expect(tracker.isPaused, isTrue);
      expect(tracker.isManualPaused, isTrue);
      expect(tracker.elapsedAt(at(600)), closeTo(3.0, 0.001));

      // 사용자가 직접 계속하기(resume)를 누른 뒤에만 이어진다.
      tracker.resume(at(600));
      expect(tracker.isPaused, isFalse);
      expect(tracker.pauseMode, LivePauseMode.none);
      final resumed = tracker.addPosition(
        _sample(time: at(601), metersNorth: 63),
      );
      expect(resumed.accepted, isTrue);
      expect(tracker.elapsedAt(at(601)), closeTo(4.0, 0.001));
    });

    test('정지 중 측정값이 계속 들어와도 3초가 지나면 자동 일시정지한다', () {
      final tracker = LiveRunTracker()..start(t0);
      tracker.addPosition(_sample(time: at(0), metersNorth: 0));
      tracker.addPosition(_sample(time: at(1), metersNorth: 3));
      tracker.addPosition(_sample(time: at(2), metersNorth: 6));

      // 3초: 아직 3초가 지나지 않았다 (0.2m / 1s = 0.2 m/s → 정지).
      final s3 = tracker.addPosition(
        _sample(time: at(3), metersNorth: 6.2),
      );
      expect(s3.accepted, isTrue);
      expect(tracker.isPaused, isFalse);

      // 5초: 마지막 움직임(2초)에서 3초 경과 → 자동 일시정지, 이 정지 측정값은 버린다.
      final s5 = tracker.addPosition(
        _sample(time: at(5), metersNorth: 6.4),
      );
      expect(s5.accepted, isFalse);
      expect(s5.reason, LiveRejectReason.paused);
      expect(tracker.isAutoPaused, isTrue);
      expect(tracker.autoPausedAt, at(5));
      expect(tracker.elapsedAt(at(5)), closeTo(5.0, 0.001));
      expect(tracker.elapsedAt(at(30)), closeTo(5.0, 0.001));
    });

    test('느린 속도(0.8 m/s 미만)가 3초 이상 이어지면 자동 일시정지한다', () {
      final tracker = LiveRunTracker()..start(t0);
      tracker.addPosition(_sample(time: at(0), metersNorth: 0));
      tracker.addPosition(_sample(time: at(1), metersNorth: 3));
      tracker.addPosition(_sample(time: at(2), metersNorth: 6));
      // 0.5m / 1s = 0.5 m/s (임계값 0.8 미만)
      tracker.addPosition(_sample(time: at(3), metersNorth: 6.5));
      tracker.addPosition(_sample(time: at(4), metersNorth: 7.0));
      expect(tracker.checkAutoPause(at(4)), isFalse);
      expect(tracker.checkAutoPause(at(5)), isTrue);
      expect(tracker.isAutoPaused, isTrue);
    });

    test('기록 시작 직후 GPS 측정값이 없으면 자동 일시정지하지 않는다', () {
      final tracker = LiveRunTracker()..start(t0);
      expect(tracker.checkAutoPause(at(30)), isFalse);
      expect(tracker.isPaused, isFalse);
    });

    test('자동 일시정지 시각은 마지막 움직임 + 3초이고, 거기까지의 시간만 인정한다', () {
      final tracker = LiveRunTracker()..start(t0);
      tracker.addPosition(_sample(time: at(0), metersNorth: 0));
      tracker.addPosition(_sample(time: at(1), metersNorth: 3));
      tracker.addPosition(_sample(time: at(2), metersNorth: 6));
      // 5.2초에 자동 일시정지 판정이 들어온 경우에도 시각은 5초(마지막 움직임 + 3초)다.
      expect(
        tracker.checkAutoPause(t0.add(const Duration(milliseconds: 5200))),
        isTrue,
      );
      expect(tracker.autoPausedAt, at(5));
      expect(tracker.elapsedAt(at(40)), closeTo(5.0, 0.001));
      // 1.5초쯤 지난 뒤 판정이 들어와도 자동 일시정지 시각은 5초로 같다.
      final tracker2 = LiveRunTracker()..start(t0);
      tracker2.addPosition(_sample(time: at(0), metersNorth: 0));
      tracker2.addPosition(_sample(time: at(1), metersNorth: 3));
      tracker2.addPosition(_sample(time: at(2), metersNorth: 6));
      expect(tracker2.checkAutoPause(t0.add(const Duration(milliseconds: 6500))), isTrue);
      expect(tracker2.autoPausedAt, at(5));
      expect(tracker2.elapsedAt(at(40)), closeTo(5.0, 0.001));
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
      expect(data.device, 'SparkRun');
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
      expect(gpx, contains('creator="SparkRun"'));
      expect(gpx, contains('<trkpt lat="'));
      expect(gpx, contains('<ele>20.0</ele>'));
      expect(gpx, contains('>2026.12.25 실시간 러닝<'));

      final parsed = GpxParser.parse(gpx, fileName: 'run_20261225_0630.gpx');
      expect(parsed.length, 4);
      expect(parsed.title, '2026.12.25 실시간 러닝');
      expect(parsed.device, 'SparkRun');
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
